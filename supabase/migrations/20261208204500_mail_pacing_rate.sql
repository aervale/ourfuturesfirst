-- Bulk email pacing, second part (David, 2026-12-08): a batch every 30 seconds, and the speed is given per minute.
-- The launch email on 2026-12-09 goes at 200 a minute (two batches of 100, 30 seconds apart: about three minutes
-- for 600 people). That is the fastest there is: one batch holds 100 at most. Anything else defaults to 100 a minute.
-- Applying this file sends nothing. Email only goes out when someone runs mail_drip_start().

-- How many a minute each kind goes at when no number is given.
create or replace function public.mail_drip_rate(p_kind text) returns integer
language sql immutable set search_path = public as $$
  select case p_kind when 'launch' then 200 else 100 end $$;   -- launch: 200 a minute, set for 2026-12-09 (David)
revoke execute on function public.mail_drip_rate(text) from public, anon, authenticated;

-- Start a bulk email: the first batch goes now, then one every 30 seconds until nobody is left.
--   select public.mail_drip_start('launch');        -- 200 a minute (the launch's own speed, see mail_drip_rate)
--   select public.mail_drip_start('launch', 100);   -- 100 a minute
-- Never call a send_*_emails function in a loop by hand: that is what took the site down.
drop function if exists public.mail_drip_start(text, integer);
create function public.mail_drip_start(p_kind text, p_per_minute integer default null) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare fn text := mail_drip_sender(p_kind);
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  if fn is null or to_regproc('public.' || fn) is null then return jsonb_build_object('error', 'unknown_kind'); end if;
  if exists (select 1 from mail_drip where kind = p_kind and done_at is null) then return jsonb_build_object('error', 'already_running'); end if;
  insert into mail_drip (kind, per_batch)
  values (p_kind, least(greatest(ceil(coalesce(p_per_minute, mail_drip_rate(p_kind)) / 2.0)::integer, 1), 100))
  on conflict (kind) do update set per_batch = excluded.per_batch, started_at = now(), last_at = null, batches = 0, sent = 0,
    left_n = null, done_at = null, note = '';
  return mail_drip_batch(p_kind);
end $$;
revoke execute on function public.mail_drip_start(text, integer) from public, anon;
grant execute on function public.mail_drip_start(text, integer) to authenticated;

-- Every 30 seconds: the next batch of whatever is running. Costs one tiny look-up when nothing is.
create or replace function public.mail_drip_tick() returns void
language plpgsql security definer set search_path = public as $$
declare k text;
begin
  for k in select kind from mail_drip where done_at is null and (last_at is null or last_at < now() - interval '20 seconds') loop
    perform mail_drip_batch(k);
  end loop;
end $$;
revoke execute on function public.mail_drip_tick() from public, anon, authenticated;
select cron.schedule('mail-drip', '30 seconds',
  'select public.mail_drip_tick() where exists (select 1 from public.mail_drip where done_at is null)');
