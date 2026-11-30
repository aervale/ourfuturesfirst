-- Confirming a sign-up with a six-digit code, sent the way the Discord code is (April, 2026-11-30).
-- The confirmation used to go through Supabase's own sign-in email (a link, sent over SMTP). Now the database makes
-- the code and hands the email straight to Resend's API, which is quicker, and a code has no link for university
-- mail scanners to open first. The person types the code on the site; their edit token (kept in the browser that
-- signed up) says which sign-up it is. The old emailed links still work for emails already sent.
--
-- Bots: the page asks for a code through the send-code function, which checks a Cloudflare Turnstile answer with
-- Cloudflare first; only that function (service_role) may call send_confirm_code. Limits behind it, as a backstop:
-- one code per sign-up every 30 seconds, 10 a day per sign-up, 8 an hour per address (test addresses, whose mail all
-- goes to our own inboxes, are exempt), 600 an hour in all; 5 wrong tries spend a code.

create table if not exists public.confirm_codes (
  signup_id  uuid primary key references public.signups(id) on delete cascade,
  code_hash  text not null,
  sent_at    timestamptz not null default now(),
  sends      int not null default 1,   -- codes sent to this sign-up in the current day
  day        date not null default current_date,
  tries      int not null default 0
);
alter table public.confirm_codes enable row level security;
revoke all on table public.confirm_codes from anon, authenticated;

-- one row per code sent, kept a day, for the hourly limits
create table if not exists public.confirm_sends (
  at    timestamptz not null default now(),
  email text not null
);
alter table public.confirm_sends enable row level security;
revoke all on table public.confirm_sends from anon, authenticated;

-- the email itself; its own function so the local test database can stand in for Resend (see seed.sql)
create or replace function public.deliver_confirm_code(p_to text, p_code text, p_uni text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare k text;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' or p_to is null then return false; end if;
  perform net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <contact@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(p_to),
      'subject', p_code || ' is your Our Futures First code',
      'text',
        'Your code: ' || p_code || E'\n\n' ||
        'Type it on ourfuturesfirst.org to confirm this is your university address. It works for 24 hours.' || E'\n\n' ||
        'If you didn''t sign up, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:28px 36px 0 36px;font-family:Georgia,''Times New Roman'',serif;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#A22C29;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:14px 36px 0 36px;font-family:Georgia,''Times New Roman'',serif;font-size:30px;line-height:34px;color:#17171A;">Thanks for adding your voice</td></tr>' ||
        '<tr><td style="padding:16px 36px 0 36px;font-family:Georgia,''Times New Roman'',serif;font-size:17px;line-height:27px;color:#33333A;">Type this code on the site to confirm this is your university address.</td></tr>' ||
        '<tr><td align="center" style="padding:26px 36px 0 36px;font-family:Georgia,''Times New Roman'',serif;font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;color:#A22C29;">' || p_code || '</td></tr>' ||
        '<tr><td align="center" style="padding:24px 36px 32px 36px;font-family:Georgia,''Times New Roman'',serif;font-size:15px;line-height:23px;color:#55555C;">It works for 24 hours' ||
          case when p_uni is not null then ' and counts you for ' || html_escape(p_uni) else '' end ||
          '. If you didn''t sign up, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_confirm_code(text, text, text) from public, anon, authenticated;

create or replace function public.send_confirm_code(p_token uuid) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s signups; c confirm_codes; code text;
begin
  select * into s from signups where edit_token = p_token;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  if s.verified_at is not null then return jsonb_build_object('ok', true, 'verified', true); end if;
  select * into c from confirm_codes where signup_id = s.id;
  if found and c.sent_at > now() - interval '30 seconds' then return jsonb_build_object('error', 'slow_down'); end if;
  if found and c.day = current_date and c.sends >= 10 then return jsonb_build_object('error', 'slow_down'); end if;
  delete from confirm_sends where at < now() - interval '1 day';
  if (not is_test_email(s.email::text) and (select count(*) from confirm_sends where email = s.email::text and at > now() - interval '1 hour') >= 8)
     or (select count(*) from confirm_sends where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;

  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into confirm_codes (signup_id, code_hash) values (s.id, discord_code_hash(s.id::text, code))
    on conflict (signup_id) do update set code_hash = excluded.code_hash, sent_at = now(), tries = 0,
      sends = case when confirm_codes.day = current_date then confirm_codes.sends + 1 else 1 end, day = current_date;
  insert into confirm_sends (email) values (s.email::text);
  if not deliver_confirm_code(mail_to(s.email::text), code, s.uni) then return jsonb_build_object('error', 'mail_off'); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.send_confirm_code(uuid) from public, anon, authenticated;
grant execute on function public.send_confirm_code(uuid) to service_role;

create or replace function public.confirm_code(p_token uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s signups; c confirm_codes; given text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
begin
  select * into s from signups where edit_token = p_token;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  if s.verified_at is null then
    select * into c from confirm_codes where signup_id = s.id;
    if not found or c.sent_at < now() - interval '24 hours' then return jsonb_build_object('error', 'expired'); end if;
    if c.tries >= 5 then return jsonb_build_object('error', 'too_many'); end if;
    if c.code_hash <> discord_code_hash(s.id::text, given) then
      update confirm_codes set tries = tries + 1 where signup_id = s.id;
      return jsonb_build_object('error', 'wrong', 'left', 4 - c.tries);
    end if;
    update signups set verified_at = now() where id = s.id returning * into s;
    delete from confirm_codes where signup_id = s.id;
  end if;
  return jsonb_build_object('entry', entry_json(s));
end $$;
revoke execute on function public.confirm_code(uuid, text) from public;
grant execute on function public.confirm_code(uuid, text) to anon, authenticated;
