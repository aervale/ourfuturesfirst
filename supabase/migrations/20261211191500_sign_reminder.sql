-- One reminder to people who expressed interest before the release and have not signed (David, 2026-12-11).
-- Wording is David's ("Signup Reminder" in his Postlaunch doc). The button is each person's own one-click link from
-- the launch email (launch_mail.sign_key), so nothing new is handed out and the page needs no change.
-- Applying this file sends nothing. Email only goes out when someone runs
--   select public.mail_drip_start('sign_reminder');     -- 100 a minute, see mail_drip_rate
-- and only after David's explicit sign-off. Never loop send_sign_reminder_emails() by hand (2026-12-08 outage).
-- Each copy carries the invisible open-count image from 20261211191000_mail_opens.sql (apply that one first, and
-- deploy the mail-open Edge Function). Nothing here changes the signups table.

-- 1. Who has been sent the reminder: once per person, ever.
create table if not exists public.sign_reminder_mail (
  signup_id uuid primary key references public.signups(id) on delete cascade,
  sent_at timestamptz not null default now());
alter table public.sign_reminder_mail enable row level security;
revoke all on table public.sign_reminder_mail from public, anon, authenticated;

-- 2. The email itself: the launch email's look, without the letter text.
create or replace function public.sign_reminder_email(s public.signups, p_key uuid, p_open uuid default null, p_site text default 'https://ourfuturesfirst.org')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  f text := 'font-family:''Source Serif 4'',Georgia,''Times New Roman'',serif;';
  pr text := 'margin:0;';
  td text := 'font-size:17px;line-height:27px;color:#33333A;';
  sign text := p_site || '/?sign=' || p_key || '&s=m';   -- s=m: this email, in visits.src (admin: "Reminder email")
  home text := p_site || '/?s=m';
  first text := split_part(btrim(coalesce(s.name, '')), ' ', 1);
  hi text;
  -- counts opened copies without saying whose (mail_opens); left out when no code is given
  px text := case when p_open is null then '' else '<img src="https://pexnchjiphwyftvhykih.supabase.co/functions/v1/mail-open?t=' || p_open || '" width="1" height="1" alt="" style="display:block;border:0;width:1px;height:1px;">' end;
  pre text := 'Sign with one click.';
  p1 text := 'Thank you for expressing interest in our letter early and helping shape it. We’ve since decided to publish a short statement instead of an open letter, and we haven’t recorded your signature yet:';
  btn text := 'Sign the statement';
  p3 text := 'Over 1000 students from 120 universities signed in the first 24 hours after release. We want your voice too! You can read the statement in full at';
  p4 text := 'Thank you for being part of this from the start!';
  p5 text := 'The Our Futures First team';
  foot text := 'You got this email because you previously signed up at ourfuturesfirst.org.';
begin
  -- A first name only when it plainly is one ("E", "CM", "Kline," get the plain greeting).
  hi := case when first ~ '^[[:alpha:]''-]{3,}$' then 'Hi ' || first || ',' else 'Hi there,' end;
  return jsonb_build_object(
    'to', mail_to(s.email::text),
    'subject', '[Action Needed] Sign Now',
    'text', hi || E'\n\n' || p1 || E'\n\n' || btn || ': ' || sign || E'\n\n' || p3 || ' ' || home || E'\n\n' || p4 || E'\n\n' || p5 || E'\n\n' || foot,
    'html',
      '<!doctype html><html><head><link href="https://fonts.googleapis.com/css2?family=Source+Serif+4:opsz,wght@8..60,400..600&display=swap" rel="stylesheet"></head><body style="margin:0;padding:0;background:#F4F3EE;">' ||
      '<div style="display:none;max-height:0;overflow:hidden;color:#F4F3EE;">' || html_escape(pre) || '</div>' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:640px;background:#FFFFFF;border-radius:10px;"><tr><td align="center" style="padding:0 24px;"><table role="presentation" align="center" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:460px;margin:0 auto;">' ||
      '<tr><td style="padding:28px 0 0 0;' || f || 'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#C68A26;"><p style="' || pr || '">Our Futures First</p></td></tr>' ||
      '<tr><td style="padding:16px 0 0 0;' || f || td || '"><p style="' || pr || '">' || html_escape(hi) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 0 0 0;' || f || td || '"><p style="' || pr || '">' || html_escape(p1) || '</p></td></tr>' ||
      '<tr><td align="center" style="padding:28px 0 0 0;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
      '<td bgcolor="#4A72C8" align="center" style="border-radius:4px;"><a href="' || replace(sign, '&', '&amp;') || '" style="display:inline-block;padding:20px 28px;' || f || 'font-size:17px;font-weight:600;letter-spacing:2.5px;text-transform:uppercase;color:#FFFFFF;text-decoration:none;border-radius:4px;text-align:center;">' || html_escape(btn) || '</a></td>' ||
      '</tr></table></td></tr>' ||
      '<tr><td style="padding:28px 0 0 0;' || f || td || '"><p style="' || pr || '">' || html_escape(p3) || ' <a href="' || home || '" style="color:#4A72C8;">ourfuturesfirst.org</a>.</p></td></tr>' ||
      '<tr><td style="padding:14px 0 0 0;' || f || td || '"><p style="' || pr || '">' || html_escape(p4) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 0 0 0;' || f || td || '"><p style="' || pr || '">' || html_escape(p5) || '</p></td></tr>' ||
      '<tr><td align="center" style="padding:24px 0 32px 0;text-align:center;' || f || 'font-size:14px;line-height:22px;color:#55555C;"><p style="' || pr || '">' || html_escape(foot) || '</p></td></tr>' ||
      '</table></td></tr></table></td></tr></table>' || px || '</body></html>');
end $$;
revoke execute on function public.sign_reminder_email(public.signups, uuid, uuid, text) from public, anon, authenticated;

-- 3. One batch. Only people who got the launch email (so they have a sign link), have not signed at this moment,
--    have not opted out, and have not had this reminder. Answers {"sent": n, "left": m} for mail_drip.
create or replace function public.send_sign_reminder_emails(p_max integer default 100)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare k text; n integer; mails jsonb; n_left integer;
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  if not launched() then return jsonb_build_object('error', 'not_launched'); end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off'); end if;
  with pick as (select s.id, l.sign_key, gen_random_uuid() as open_token from signups s join launch_mail l on l.signup_id = s.id
                where s.verified_at is not null and not is_test_dom(s.dom) and mail_to(s.email::text) is not null
                  and not exists (select 1 from signatures g where g.signup_id = s.id)
                  and not exists (select 1 from email_optout o where lower(o.email::text) = lower(s.email::text))
                  and not exists (select 1 from sign_reminder_mail m where m.signup_id = s.id)
                order by s.verified_at limit least(greatest(p_max, 1), 100) for update of s skip locked),
       made as (insert into sign_reminder_mail (signup_id) select id from pick returning signup_id),
       -- the open-count codes are stored by themselves, not beside the person (mail_opens)
       opens as (insert into mail_opens (token, kind) select open_token, 'sign_reminder' from pick)
  select count(*), jsonb_agg(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
           'to', jsonb_build_array(e ->> 'to'), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
    into n, mails
  from made join pick on pick.id = made.signup_id join signups s on s.id = made.signup_id, lateral sign_reminder_email(s, pick.sign_key, pick.open_token) e;
  if n = 0 then return jsonb_build_object('sent', 0, 'left', 0); end if;
  perform net.http_post(url := 'https://api.resend.com/emails/batch',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'), body := mails);
  select count(*) into n_left from signups s join launch_mail l on l.signup_id = s.id
    where s.verified_at is not null and not is_test_dom(s.dom) and mail_to(s.email::text) is not null
      and not exists (select 1 from signatures g where g.signup_id = s.id)
      and not exists (select 1 from email_optout o where lower(o.email::text) = lower(s.email::text))
      and not exists (select 1 from sign_reminder_mail m where m.signup_id = s.id);
  return jsonb_build_object('sent', n, 'left', n_left);
end $$;
revoke execute on function public.send_sign_reminder_emails(integer) from public, anon, authenticated;

-- 4. Its line in the pacing switchboard (speed: the default 100 a minute).
create or replace function public.mail_drip_sender(p_kind text) returns text
language sql immutable set search_path = public as $$
  select case p_kind when 'reminder' then 'send_reminder_emails' when 'launch' then 'send_launch_emails'
                     when 'sign_reminder' then 'send_sign_reminder_emails' end $$;
revoke execute on function public.mail_drip_sender(text) from public, anon, authenticated;
