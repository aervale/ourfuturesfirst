-- Three things:
-- 1. Invitations: the sender chooses whether their first name goes in the email (named) or not (anonymous), and
--    addresses that were already invited by anyone, have signed up, or asked not to be emailed are skipped up front,
--    reported back as "skipped", and do not count toward the sender's 20.
-- 2. Unsubscribe: every invitation carries a "Don't email me again" link (and a List-Unsubscribe header). Using it
--    puts the address in email_optout, which every email we send must respect. Keys are per address and unguessable.
-- 3. Discord: anyone whose confirmed sign-up offered to organize writes an introduction of at least 100 characters.

alter table public.invites add column if not exists named boolean not null default true;

create table if not exists public.email_optout (
  email citext primary key,
  at    timestamptz not null default now()
);
alter table public.email_optout enable row level security;

create table if not exists public.unsub_keys (
  email citext primary key,
  key   uuid not null unique default gen_random_uuid()
);
alter table public.unsub_keys enable row level security;
revoke all on table public.email_optout, public.unsub_keys from anon, authenticated;

-- The unsubscribe key for an address, made the first time it is asked for. Internal.
create or replace function public.unsub_key(p_email text) returns uuid
language plpgsql security definer set search_path = public as $$
declare k uuid; e citext := lower(trim(p_email));
begin
  insert into unsub_keys (email) values (e) on conflict (email) do nothing;
  select key into k from unsub_keys where email = e;
  return k;
end $$;
revoke execute on function public.unsub_key(text) from public, anon, authenticated;

-- Called by the page at ourfuturesfirst.org/?unsub=<key>.
create or replace function public.unsubscribe(p_key uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e citext;
begin
  select email into e from unsub_keys where key = p_key;
  if e is null then return jsonb_build_object('ok', false); end if;
  insert into email_optout (email) values (e) on conflict (email) do nothing;
  return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.unsubscribe(uuid) from public;
grant execute on function public.unsubscribe(uuid) to anon, authenticated;

-- ---------- Invitations ----------
drop function if exists public.send_invites(uuid, text[]);
drop function if exists public.send_invites_unlimited(uuid, text[]);

create function public.send_invites_unlimited(p_token uuid, p_emails text[], p_named boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r signups; have int; added int := 0; skipped int := 0; e text;
begin
  select * into r from signups where edit_token = p_token;
  if not found then raise exception 'not_found'; end if;
  if r.verified_at is null then raise exception 'not_confirmed'; end if;
  select count(*) into have from invites where signup_id = r.id;
  foreach e in array coalesce(p_emails, '{}') loop
    e := lower(trim(e));
    continue when e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 or e = lower(r.email::text);
    -- one invitation per address, ever; none to people who signed up or asked us not to email them
    if exists (select 1 from invites x where x.email = e::citext)
       or exists (select 1 from signups x where x.email = e::citext)
       or exists (select 1 from email_optout x where x.email = e::citext) then
      skipped := skipped + 1;
      continue;
    end if;
    exit when have + added >= 20;
    insert into invites (signup_id, email, named) values (r.id, e, coalesce(p_named, true)) on conflict do nothing;
    if found then added := added + 1; end if;
  end loop;
  return jsonb_build_object('added', added, 'skipped', skipped, 'total', have + added, 'limit', 20);
end $$;

create function public.send_invites(p_token uuid, p_emails text[], p_named boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform throttle_check('invite', 40, 2000);
  return send_invites_unlimited(p_token, p_emails, p_named);
end $$;

revoke execute on function public.send_invites_unlimited(uuid, text[], boolean) from public, anon, authenticated;
revoke execute on function public.send_invites(uuid, text[], boolean) from public;
grant execute on function public.send_invites(uuid, text[], boolean) to anon, authenticated;

-- One invitation email: named or anonymous as the sender chose, never to an address that opted out, with a plain-text
-- copy, an unsubscribe link and a List-Unsubscribe header.
create or replace function public.send_invite_email(p_id uuid) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  i invites; s signups; k text; who text; link text; unsub text; body text; txt text; rid bigint;
begin
  select * into i from invites where id = p_id;
  if not found or i.sent_at is not null then return false; end if;
  -- one invitation per address, ever, and none to someone who has signed up or opted out. Skipped invitations are
  -- marked sent with no request number.
  if exists (select 1 from invites x where x.email = i.email and x.id <> i.id and x.sent_at is not null)
     or exists (select 1 from signups x where x.email = i.email::text)
     or exists (select 1 from email_optout x where x.email = i.email) then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return false; end if;
  select * into s from signups where id = i.signup_id;
  -- first name only, only if the sender chose to be named, and only if it passes the same screen as the public list
  who := case when i.named and s.name <> '' and name_ok(s.name) then split_part(trim(s.name), ' ', 1) else '' end;
  link := 'https://ourfuturesfirst.org/?r=' || s.ref || '&s=e';
  unsub := 'https://ourfuturesfirst.org/?unsub=' || unsub_key(i.email::text);
  body :=
    '<p>' || case when who <> '' then html_escape(who) || ' at ' || html_escape(s.uni) else 'Someone at ' || html_escape(s.uni) end ||
    ' thought you would want to hear about this.</p>' ||
    '<p>Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. ' ||
    'Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.</p>' ||
    '<p><a href="' || replace(link, '&', '&amp;') || '">Add your voice</a></p>' ||
    '<p style="color:#777;font-size:13px">You got this one email because ' || case when who <> '' then html_escape(who) else 'someone' end ||
    ' typed your address on ourfuturesfirst.org. We will not email you again unless you sign up yourself. ' ||
    '<a href="' || unsub || '" style="color:#777">Don''t email me again</a></p>';
  txt :=
    case when who <> '' then who || ' at ' || s.uni else 'Someone at ' || s.uni end || ' thought you would want to hear about this.' || E'\n\n' ||
    'Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. ' ||
    'Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.' || E'\n\n' ||
    'Add your voice: ' || link || E'\n\n' ||
    'You got this one email because ' || case when who <> '' then who else 'someone' end || ' typed your address on ourfuturesfirst.org. ' ||
    'We will not email you again unless you sign up yourself. To make sure of it: ' || unsub;
  select net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <invites@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(i.email::text),
      'subject', case when who <> '' then who || ' invited you to help write an open letter on AI' else 'You''re invited to help write an open letter on AI' end,
      'headers', jsonb_build_object('List-Unsubscribe', '<' || unsub || '>'),
      'html', body,
      'text', txt)
  ) into rid;
  update invites set sent_at = now(), request_id = rid where id = p_id;
  return true;
end $$;

-- ---------- Discord: organizers introduce themselves properly ----------
create or replace function public.discord_start(p_discord_id text, p_email text, p_intro text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  e text := lower(trim(coalesce(p_email, ''))); i text := left(trim(coalesce(p_intro, '')), 1000); u jsonb; k text; code text;
begin
  if p_discord_id !~ '^[0-9]{5,25}$' then return jsonb_build_object('error', 'bad_request'); end if;
  if e !~ '^[^\s@]+@[^\s@]+$' or length(e) > 160 then return jsonb_build_object('error', 'bad_email'); end if;
  if char_length(i) < 20 then return jsonb_build_object('error', 'short_intro'); end if;
  u := lookup_uni(e);
  if u is null then return jsonb_build_object('error', 'not_university'); end if;
  -- someone whose confirmed sign-up offered to organize writes at least 100 characters
  if char_length(i) < 100 and exists (select 1 from signups x where x.email = e::citext and x.verified_at is not null and 'lead' = any(x.spread)) then
    return jsonb_build_object('error', 'short_organizer_intro', 'have', char_length(i));
  end if;

  delete from discord_asks where at < now() - interval '1 day';
  if (select count(*) from discord_asks where discord_id = p_discord_id and at > now() - interval '1 hour') >= 5
     or (select count(*) from discord_asks where email = e and at > now() - interval '1 hour') >= 3
     or (select count(*) from discord_asks where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;

  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into discord_asks (discord_id, email) values (p_discord_id, e);
  insert into discord_codes (discord_id, email, code_hash, intro) values (p_discord_id, e, discord_code_hash(p_discord_id, code), i)
    on conflict (discord_id) do update set email = excluded.email, code_hash = excluded.code_hash, intro = excluded.intro, tries = 0, created_at = now();

  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off', 'uni', u->>'name'); end if;

  perform net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <contact@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(e),
      'subject', code || ' is your Our Futures First Discord code',
      'text',
        'Your code for the Our Futures First Discord server: ' || code || E'\n\n' ||
        'Type it into Discord to join the chat for ' || (u->>'name') || '. It works for an hour.' || E'\n\n' ||
        'Someone typed this address in our Discord server. If that was not you, ignore this email and nothing happens.',
      'html',
        '<p>Your code for the Our Futures First Discord server:</p>' ||
        '<p style="font-size:28px;font-weight:700;letter-spacing:4px">' || code || '</p>' ||
        '<p>Type it into Discord to join the chat for ' || html_escape(u->>'name') || '. It works for an hour.</p>' ||
        '<p style="color:#777;font-size:13px">Someone typed this address in our Discord server. If that was not you, ignore this email and nothing happens.</p>')
  );
  return jsonb_build_object('ok', true, 'uni', u->>'name');
end $$;
