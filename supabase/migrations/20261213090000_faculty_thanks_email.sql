-- The thank-you email to faculty once an admin has approved their endorsement (April, 2026-12-09).
-- It goes out at 10am Eastern on the day after the approval, once each; support_thanks remembers who got it.
-- Wording is April's. Someone un-approved or hidden before 10am gets nothing. Nothing here changes supporters.
-- NOT YET ON LIVE: waits for April's go-ahead. Applying it makes the hourly job, which starts the sending.
-- Never call send_support_thanks() without an address by hand: that emails everyone due. support_thanks_due() only looks.

create table if not exists public.support_thanks (
  supporter_id uuid primary key references public.supporters (id) on delete cascade,
  sent_at timestamptz not null default now());
alter table public.support_thanks enable row level security;
revoke all on table public.support_thanks from public, anon, authenticated;

-- The email for one person: "Dear Professor <last name>", then the line as it is shown on the site.
create or replace function public.support_thanks_email(p_name text, p_title text, p_uni text) returns jsonb
language plpgsql immutable set search_path = public as $$
declare
  f text := 'font-family:Georgia,''Times New Roman'',serif;';
  pr text := 'margin:0;';
  td text := 'font-size:17px;line-height:27px;color:#33333A;';
  nm text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
  -- endings that are not the last name ("Jr.", "III", ", PhD") are left out of the greeting only
  parts text[] := string_to_array(regexp_replace(nm, '(,?\s+(jr|sr|ii|iii|iv|ph\.?\s?d|m\.?d)\.?)+$', '', 'i'), ' ');
  last text := coalesce(parts[array_length(parts, 1)], '');
  hi text := 'Dear Professor ' || last || ',';
  p1 text := 'Thank you for endorsing Our Futures First! Your name will now appear publicly alongside the names of the students who have signed as:';
  line text := concat_ws(', ', nullif(nm, ''), nullif(trim(coalesce(p_title, '')), ''), nullif(trim(coalesce(p_uni, '')), ''));
  p2a text := 'You can see it at ';
  p2b text := '. If anything needs to be corrected or you''d like to be removed, just reply to this email!';
  p3 text := 'Thank you so much for taking the time to support our cause,';
  sig text := 'Our Futures First team';
begin
  return jsonb_build_object(
    'subject', 'Thank you for endorsing Our Futures First!',
    'text', hi || E'\n\n' || p1 || E'\n\n' || line || E'\n\n' || p2a || 'ourfuturesfirst.org' || p2b || E'\n\n' || p3 || E'\n' || sig,
    'html',
      '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
      '<div style="display:none;max-height:0;overflow:hidden;color:#F4F3EE;">Your endorsement is now on the public list.</div>' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
      '<tr><td style="padding:28px 36px 0 36px;' || f || 'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#4A72C8;"><p style="' || pr || '">Our Futures First</p></td></tr>' ||
      '<tr><td style="padding:16px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(hi) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p1) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(line) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p2a) ||
        '<a href="https://ourfuturesfirst.org/" style="color:#4A72C8;">ourfuturesfirst.org</a>' || html_escape(p2b) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 32px 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p3) || '<br>' || html_escape(sig) || '</p></td></tr>' ||
      '</table></td></tr></table></body></html>');
end $$;
revoke execute on function public.support_thanks_email(text, text, text) from public, anon, authenticated;

-- Who is due at a given moment: code confirmed, approved on an earlier day (Eastern time), not hidden, not a test
-- address, not sent before. Looks only.
create or replace function public.support_thanks_due(p_now timestamptz default now()) returns setof uuid
language sql stable set search_path = public as $$
  select r.id from supporters r
  where r.verified_at is not null and r.approved_at is not null and not r.hidden and not is_test_dom(r.dom)
    and mail_to(r.email::text) is not null
    and (r.approved_at at time zone 'America/New_York')::date < (p_now at time zone 'America/New_York')::date
    and not exists (select 1 from support_thanks t where t.supporter_id = r.id)
  order by r.approved_at
$$;
revoke execute on function public.support_thanks_due(timestamptz) from public, anon, authenticated;

-- Is it the 10am hour in New York?
create or replace function public.support_thanks_hour(p_now timestamptz default now()) returns boolean
language sql stable as $$ select extract(hour from p_now at time zone 'America/New_York') = 10 $$;
revoke execute on function public.support_thanks_hour(timestamptz) from public, anon, authenticated;

-- Send it to everyone due, up to 100 a run.
-- p_test_to: send one copy to that address instead, for a made-up professor (or p_name, p_title, p_uni); nothing is
-- recorded and nobody on the list is emailed. Admins only.
create or replace function public.send_support_thanks(p_test_to text default null, p_name text default 'Jane Doe',
  p_title text default 'Associate Professor of Physics', p_uni text default 'MIT') returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare k text; n integer; mails jsonb;
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off'); end if;
  if p_test_to is not null then
    select 1, jsonb_build_array(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
             'to', jsonb_build_array(trim(p_test_to)), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
      into n, mails from support_thanks_email(p_name, p_title, p_uni) e;
  else
    with pick as (select r.id from supporters r where r.id in (select support_thanks_due())
                  order by r.approved_at limit 100 for update of r skip locked),
         made as (insert into support_thanks (supporter_id) select id from pick on conflict do nothing returning supporter_id)
    select count(*), jsonb_agg(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
             'to', jsonb_build_array(mail_to(r.email::text)), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
      into n, mails
    from made join supporters r on r.id = made.supporter_id, lateral support_thanks_email(r.name, r.title, r.uni) e;
  end if;
  if coalesce(n, 0) = 0 then return jsonb_build_object('sent', 0); end if;
  perform net.http_post(url := 'https://api.resend.com/emails/batch',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'), body := mails);
  return jsonb_build_object('sent', n);
end $$;
revoke execute on function public.send_support_thanks(text, text, text, text) from public, anon, authenticated;

-- The 10am Eastern run. The job fires every hour and does nothing unless it is 10 in New York, so it stays at
-- 10am through daylight saving. The local database has no pg_cron, so there the job is not made.
create or replace function public.support_thanks_tick() returns void
language plpgsql security definer set search_path = public as $$
begin
  if support_thanks_hour() then perform send_support_thanks(); end if;
end $$;
revoke execute on function public.support_thanks_tick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('faculty-thanks', '0 * * * *', 'select public.support_thanks_tick()');
  end if;
end $$;
