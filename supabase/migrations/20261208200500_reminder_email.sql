-- The day-before reminder (April, 2026-12-08): one email to everyone who signed up, confirmed or not, saying the
-- letter opens tomorrow at 3pm ET, with their own sharing link. Sent once each; reminder_mail remembers who got it.
-- Wording is April's. Nothing here changes the signups table.

create table if not exists public.reminder_mail (
  signup_id uuid primary key references public.signups (id) on delete cascade,
  sent_at timestamptz not null default now());
alter table public.reminder_mail enable row level security;
revoke all on table public.reminder_mail from public, anon, authenticated;

-- The reminder for one person.
create or replace function public.reminder_email(s signups, p_site text default 'https://ourfuturesfirst.org') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  f text := 'font-family:Georgia,''Times New Roman'',serif;';
  pr text := 'margin:0;';
  td text := 'font-size:17px;line-height:27px;color:#33333A;';
  who text := case when s.name <> '' and name_ok(s.name) then split_part(trim(s.name), ' ', 1) else 'there' end;
  share text := p_site || '/?r=' || s.ref; -- no source tag: this link is for passing on, however they send it
  shown text := replace(replace(p_site, 'https://', ''), 'http://', '') || '/?r=' || s.ref;
  hi text := 'Hi ' || who || ',';
  p1 text := 'Thanks for expressing your interest in Our Futures First!';
  p2 text := 'We want to remind you that our student open letter opens for signatures tomorrow at 3pm ET. We would greatly appreciate your help in two ways:';
  a1 text := 'Today, bring one or more friends.';
  b1 text := ' Please send your personal sharing link to any friends who haven''t yet signed up: ';
  c1 text := 'You can see the list of sign-ups ';
  a2 text := 'Tomorrow, post with us.';
  b2 text := ' At 3pm ET tomorrow, we''d like every signatory to share the same Instagram story to show that students demand a say in our future. It takes 30 seconds, and templates are at ';
  p3 text := 'Thank you so much for being a part of this, and see you at 3pm tomorrow!';
  foot text := 'You got this email because you signed up at ourfuturesfirst.org.';
  a text := 'style="color:#A22C29;"';
begin
  return jsonb_build_object(
    'to', mail_to(s.email::text),
    'subject', 'Letter Drop Tomorrow @ 3pm',
    'text', hi || E'\n\n' || p1 || E'\n\n' || p2 || E'\n\n' ||
      '1. ' || a1 || b1 || share || E'\n   ' || c1 || 'here: ' || p_site || E'/\n\n' ||
      '2. ' || a2 || b2 || 'ourfuturesfirst.org.' || E'\n\n' || p3 || E'\n\n' || foot,
    'html',
      '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
      '<div style="display:none;max-height:0;overflow:hidden;color:#F4F3EE;">The letter opens for signatures tomorrow at 3pm ET. Two things you can do.</div>' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
      '<tr><td style="padding:28px 36px 0 36px;' || f || 'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#A22C29;"><p style="' || pr || '">Our Futures First</p></td></tr>' ||
      '<tr><td style="padding:16px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(hi) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p1) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p2) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">1. <strong style="color:#17171A;">' || html_escape(a1) || '</strong>' || html_escape(b1) ||
        '<a href="' || replace(share, '&', '&amp;') || '" ' || a || '>' || html_escape(shown) || '</a>. ' || html_escape(c1) || '<a href="' || p_site || '/" ' || a || '>here</a>.</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">2. <strong style="color:#17171A;">' || html_escape(a2) || '</strong>' || html_escape(b2) ||
        '<a href="' || p_site || '/" ' || a || '>ourfuturesfirst.org</a>.</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p3) || '</p></td></tr>' ||
      '<tr><td align="center" style="padding:24px 36px 32px 36px;text-align:center;' || f || 'font-size:14px;line-height:22px;color:#55555C;"><p style="' || pr || '">' || html_escape(foot) || '</p></td></tr>' ||
      '</table></td></tr></table></body></html>');
end $$;
revoke execute on function public.reminder_email(signups, text) from public, anon, authenticated;

-- Send the reminder to people who have not had it, up to 100 a call (one Resend batch request), oldest first.
-- Run it again until "left" is 0. p_only: a single address, to see it in a real inbox first; that send is not
-- recorded, so the person still gets the real one. Test sign-ups (0@david.test and the like) are left out. Admins only.
create or replace function public.send_reminder_emails(p_max integer default 100, p_only text default null) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare k text; n integer; mails jsonb; n_left integer;
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off'); end if;
  if p_only is not null then
    select count(*), jsonb_agg(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
             'to', jsonb_build_array(e ->> 'to'), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
      into n, mails
    from signups s, lateral reminder_email(s) e where lower(s.email::text) = lower(trim(p_only)) and not is_test_dom(s.dom);
  else
    with pick as (select s.id from signups s
                  where not is_test_dom(s.dom) and mail_to(s.email::text) is not null
                    and not exists (select 1 from reminder_mail m where m.signup_id = s.id)
                  order by s.created_at limit least(greatest(p_max, 1), 100) for update of s skip locked),
         made as (insert into reminder_mail (signup_id) select id from pick returning signup_id)
    select count(*), jsonb_agg(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
             'to', jsonb_build_array(e ->> 'to'), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
      into n, mails
    from made join signups s on s.id = made.signup_id, lateral reminder_email(s) e;
  end if;
  if n = 0 then return jsonb_build_object('sent', 0, 'left', 0); end if;
  perform net.http_post(url := 'https://api.resend.com/emails/batch',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'), body := mails);
  select count(*) into n_left from signups s where not is_test_dom(s.dom)
    and not exists (select 1 from reminder_mail m where m.signup_id = s.id);
  return jsonb_build_object('sent', n, 'left', n_left);
end $$;
revoke execute on function public.send_reminder_emails(integer, text) from public, anon;
grant execute on function public.send_reminder_emails(integer, text) to authenticated;
