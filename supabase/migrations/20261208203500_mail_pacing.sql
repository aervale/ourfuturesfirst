-- Bulk email goes out a batch a minute, not all at once (David, 2026-12-08).
-- Why: the reminder went to 664 people inside one minute. The email service reported some 1,300 events back in
-- the same seconds, and university mail systems opened the links in every copy to check them: about 2,000 page
-- requests in 20 seconds. The backend's 20 database connections ran out and the public page showed 0 for two minutes.
-- Nothing here changes the signups table or the functions that write the emails.

-- 1. One row per bulk email being sent in batches.
create table if not exists public.mail_drip (
  kind text primary key,
  per_batch integer not null,
  started_at timestamptz not null default now(),
  last_at timestamptz,
  batches integer not null default 0,
  sent integer not null default 0,
  left_n integer,
  done_at timestamptz,
  note text not null default '');
alter table public.mail_drip enable row level security;
revoke all on table public.mail_drip from public, anon, authenticated;

-- The sender behind each kind. Each takes "how many" first and answers {"sent": n, "left": m} or {"error": "..."}.
create or replace function public.mail_drip_sender(p_kind text) returns text
language sql immutable set search_path = public as $$
  select case p_kind when 'reminder' then 'send_reminder_emails' when 'launch' then 'send_launch_emails' end $$;
revoke execute on function public.mail_drip_sender(text) from public, anon, authenticated;

-- One batch of one kind. Stops the drip when nothing is left, when the sender reports an error, or when it fails.
create or replace function public.mail_drip_batch(p_kind text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare d mail_drip; fn text; r jsonb;
begin
  select * into d from mail_drip where kind = p_kind and done_at is null for update skip locked;
  if not found then return jsonb_build_object('error', 'not_running'); end if;
  fn := mail_drip_sender(p_kind);
  begin
    execute format('select public.%I(%s)', fn, d.per_batch) into r;
  exception when others then
    r := jsonb_build_object('error', left(sqlerrm, 200));
  end;
  if r ? 'error' then
    update mail_drip set done_at = now(), note = 'stopped: ' || (r ->> 'error') where kind = p_kind;
  else
    update mail_drip set last_at = now(), batches = batches + 1, sent = sent + coalesce((r ->> 'sent')::integer, 0),
      left_n = coalesce((r ->> 'left')::integer, 0),
      done_at = case when coalesce((r ->> 'sent')::integer, 0) = 0 or coalesce((r ->> 'left')::integer, 0) = 0 then now() end,
      note = case when coalesce((r ->> 'sent')::integer, 0) = 0 or coalesce((r ->> 'left')::integer, 0) = 0 then 'finished' else '' end
    where kind = p_kind;
  end if;
  return r;
end $$;
revoke execute on function public.mail_drip_batch(text) from public, anon, authenticated;

-- Start a bulk email: the first batch goes now, then one a minute until nobody is left.
--   select public.mail_drip_start('launch');        -- 50 a minute
--   select public.mail_drip_start('launch', 100);   -- 100 a minute (the most one batch can hold)
-- Never call a send_*_emails function in a loop by hand: that is what took the site down.
create or replace function public.mail_drip_start(p_kind text, p_per_batch integer default 50) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare fn text := mail_drip_sender(p_kind);
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  if fn is null or to_regproc('public.' || fn) is null then return jsonb_build_object('error', 'unknown_kind'); end if;
  if exists (select 1 from mail_drip where kind = p_kind and done_at is null) then return jsonb_build_object('error', 'already_running'); end if;
  insert into mail_drip (kind, per_batch) values (p_kind, least(greatest(coalesce(p_per_batch, 50), 1), 100))
  on conflict (kind) do update set per_batch = excluded.per_batch, started_at = now(), last_at = null, batches = 0, sent = 0,
    left_n = null, done_at = null, note = '';
  return mail_drip_batch(p_kind);
end $$;
revoke execute on function public.mail_drip_start(text, integer) from public, anon;
grant execute on function public.mail_drip_start(text, integer) to authenticated;

-- Stop one early. People not yet sent it stay unsent; starting again picks up where it stopped.
create or replace function public.mail_drip_stop(p_kind text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  update mail_drip set done_at = now(), note = 'stopped by hand' where kind = p_kind and done_at is null;
  return jsonb_build_object('stopped', found);
end $$;
revoke execute on function public.mail_drip_stop(text) from public, anon;
grant execute on function public.mail_drip_stop(text) to authenticated;

-- How it is going.
create or replace function public.mail_drip_status() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  return coalesce((select jsonb_agg(to_jsonb(d) order by d.started_at desc) from mail_drip d), '[]'::jsonb);
end $$;
revoke execute on function public.mail_drip_status() from public, anon;
grant execute on function public.mail_drip_status() to authenticated;

-- Every minute: the next batch of whatever is running. Costs one tiny look-up when nothing is.
create or replace function public.mail_drip_tick() returns void
language plpgsql security definer set search_path = public as $$
declare k text;
begin
  for k in select kind from mail_drip where done_at is null and (last_at is null or last_at < now() - interval '45 seconds') loop
    perform mail_drip_batch(k);
  end loop;
end $$;
revoke execute on function public.mail_drip_tick() from public, anon, authenticated;
select cron.schedule('mail-drip', '* * * * *',
  'select public.mail_drip_tick() where exists (select 1 from public.mail_drip where done_at is null)');

-- 2. mail_event(): the same check and the same row, without clearing out old rows on every single event.
-- That clean-up now runs once a day.
create or replace function public.mail_event(p_svix_id text, p_ts text, p_sig text, p_body text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare
  k text; want text; j jsonb; d jsonb; who text; sent timestamptz; asked timestamptz; t text;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_webhook_secret' limit 1;
  if k is null or k = '' then return 'no_secret'; end if;
  if p_ts !~ '^\d{9,11}$' or abs(extract(epoch from now()) - p_ts::bigint) > 600 then return 'stale'; end if;
  want := encode(hmac(convert_to(p_svix_id || '.' || p_ts || '.' || p_body, 'UTF8'), decode(regexp_replace(k, '^whsec_', ''), 'base64'), 'sha256'), 'base64');
  if not exists (select 1 from regexp_split_to_table(coalesce(p_sig, ''), '\s+') s where split_part(s, ',', 2) = want) then
    return 'bad_signature';
  end if;

  j := p_body::jsonb; d := j -> 'data';
  t := regexp_replace(coalesce(j ->> 'type', ''), '^email\.', '');
  if d ->> 'email_id' is null or t = '' then return 'ok'; end if;   -- not about an email: nothing to keep
  who := lower(d -> 'to' ->> 0);
  sent := (d ->> 'created_at')::timestamptz;

  -- the request behind it, read the moment the email goes out (later sign-ups to the same address overwrite it)
  if t = 'sent' then
    select greatest(u.confirmation_sent_at, u.recovery_sent_at) into asked from auth.users u where lower(u.email) = who;
    if asked is null or asked > sent + interval '5 seconds' or asked < sent - interval '1 hour' then
      select i.created_at into asked from invites i where lower(i.email::text) = who and i.created_at <= sent + interval '5 seconds'
        order by i.created_at desc limit 1;
    end if;
  end if;

  insert into mail_events (svix_id, email_id, type, at, sent_at, recipient, subject, detail, queued_s)
  values (p_svix_id, d ->> 'email_id', t, coalesce((j ->> 'created_at')::timestamptz, now()), sent, who,
          left(coalesce(d ->> 'subject', ''), 200),
          left(coalesce(d -> 'bounce' ->> 'message', d -> 'failed' ->> 'reason', d -> 'delivery_delayed' ->> 'message', ''), 500),
          case when asked is not null and asked >= sent - interval '1 hour' then round(extract(epoch from sent - asked)::numeric, 1) end)
  on conflict (svix_id) do nothing;
  return 'ok';
end $$;
select cron.schedule('mail-events-trim', '17 9 * * *',
  $$delete from public.mail_events where at < now() - interval '120 days'$$);
