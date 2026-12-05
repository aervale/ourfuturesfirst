-- Signing in on the main page uses a six-digit code instead of an emailed link (David, 2026-12-04).
--
-- Before, "Sign in" used Supabase's own magic link, whose email still said "Thanks for adding your voice". Now it
-- works like the confirmation code: the page passes the bot check, the send-code function calls send_signin_code
-- (only that function may), and the database emails the code straight through Resend in a sign-in email of its own.
-- The page then trades the address and code for the sign-up (signin_with_code), the same entry a saved edit token
-- brings back. A right code also confirms a sign-up that wasn't confirmed yet, as the link did.
-- Whether an address has a sign-up is never given away: an unknown address gets the same answers as a known one.
-- The admin page still signs in with a link.

create table if not exists public.signin_codes (
  signup_id uuid primary key references public.signups(id) on delete cascade,
  code_hash text not null,
  sent_at timestamptz not null default now(),
  sends integer not null default 1,
  day date not null default current_date,
  tries integer not null default 0
);
alter table public.signin_codes enable row level security;
revoke all on public.signin_codes from anon, authenticated;

create or replace function public.deliver_signin_code(p_to text, p_code text) returns boolean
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
      'subject', p_code || ' is your Our Futures First sign-in code',
      'text',
        'Your sign-in code: ' || p_code || E'\n\n' ||
        'Type it on ourfuturesfirst.org to open your sign-up. It works for 30 minutes.' || E'\n\n' ||
        'If you didn''t ask to sign in, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:30px;line-height:36px;color:#17171A;">Your sign-in code</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to open your sign-up.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border-radius:10px;background:#FBF7F2;font-family:Menlo,Consolas,''Courier New'',monospace;font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;font-variant-numeric:lining-nums tabular-nums;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;font-family:Georgia,''Times New Roman'',serif;font-size:15px;line-height:24px;color:#55555C;">It works for 30 minutes. If you didn''t ask to sign in, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_signin_code(text, text) from public, anon, authenticated;

-- Makes and emails a sign-in code. Answers {ok: true} whether or not the address has a sign-up.
-- Limits: one code every 30 seconds and 10 a day per sign-up, and the confirmation email's limits shared with it
-- (8 an hour per address, 600 an hour in all, logged in confirm_sends).
create or replace function public.send_signin_code(p_email text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s signups; c signin_codes; code text; addr text := lower(trim(coalesce(p_email, '')));
begin
  if addr !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(addr) > 160 then return jsonb_build_object('error', 'bad_request'); end if;
  delete from confirm_sends where at < now() - interval '1 day';
  if (not is_test_email(addr) and (select count(*) from confirm_sends where email = addr and at > now() - interval '1 hour') >= 8)
     or (select count(*) from confirm_sends where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;
  select * into s from signups where email = addr;
  if not found then
    insert into confirm_sends (email) values (addr);
    return jsonb_build_object('ok', true);
  end if;
  select * into c from signin_codes where signup_id = s.id;
  if found and (c.sent_at > now() - interval '30 seconds' or (c.day = current_date and c.sends >= 10)) then
    return jsonb_build_object('error', 'slow_down');
  end if;

  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into signin_codes (signup_id, code_hash) values (s.id, discord_code_hash(s.id::text, code))
    on conflict (signup_id) do update set code_hash = excluded.code_hash, sent_at = now(), tries = 0,
      sends = case when signin_codes.day = current_date then signin_codes.sends + 1 else 1 end, day = current_date;
  insert into confirm_sends (email) values (s.email::text);
  if not deliver_signin_code(mail_to(s.email::text), code) then return jsonb_build_object('error', 'mail_off'); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.send_signin_code(text) from public, anon, authenticated;
grant execute on function public.send_signin_code(text) to service_role;

-- Trades an address and its code for the sign-up. A code works for 30 minutes and allows 5 tries; each browser
-- also gets 30 tries an hour across all addresses (throttle_check).
create or replace function public.signin_with_code(p_email text, p_code text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s signups; c signin_codes; given text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
begin
  perform throttle_check('signin_code', 30, 3000);
  select * into s from signups where email = lower(trim(coalesce(p_email, '')));
  if not found then return jsonb_build_object('error', 'wrong'); end if;
  select * into c from signin_codes where signup_id = s.id;
  if not found then return jsonb_build_object('error', 'wrong'); end if;
  if c.tries >= 5 then return jsonb_build_object('error', 'too_many'); end if;
  if c.code_hash <> discord_code_hash(s.id::text, given) then
    update signin_codes set tries = tries + 1 where signup_id = s.id;
    return jsonb_build_object('error', 'wrong');
  end if;
  if c.sent_at < now() - interval '30 minutes' then return jsonb_build_object('error', 'expired'); end if;
  delete from signin_codes where signup_id = s.id;
  if s.verified_at is null then
    update signups set verified_at = now() where id = s.id returning * into s;
    delete from confirm_codes where signup_id = s.id;
  end if;
  return jsonb_build_object('entry', entry_json(s));
end $$;
revoke execute on function public.signin_with_code(text, text) from public;
grant execute on function public.signin_with_code(text, text) to anon, authenticated;
