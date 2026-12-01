-- Faculty and staff no longer back the letter before it's final (David, 2026-12-01). Instead they ask to hear when it's
-- out: the same box, table and six-digit code as before, minus the statement, and nothing about them is shown on the
-- site. Their details are only on the admin page. When the letter is out we email them so they can read it and decide.
--
-- 1. The code email says that, instead of "you'll be listed with the letter's supporters".
-- 2. supporters_list() returns nobody, whatever the `faculty` switch says, since nobody here has endorsed anything.

create or replace function public.deliver_support_code(p_to text, p_code text, p_uni text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare k text; g text := 'font-family:Georgia,''Times New Roman'',serif;';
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
        'Type it on ourfuturesfirst.org to confirm this is your university address, and we''ll email you when the letter is out. It works for 24 hours.' || E'\n\n' ||
        'If you didn''t ask for this, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;' || g || 'font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:30px;line-height:36px;color:#17171A;">Here''s your code</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to confirm this is your university address, and we''ll email you when the letter is out.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border:2px solid #9E1A1A;border-radius:10px;background:#FBF7F2;' || g || 'font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;' || g || 'font-size:15px;line-height:24px;color:#55555C;">It works for 24 hours. If you didn''t ask for this, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_support_code(text, text, text) from public, anon, authenticated;

create or replace function public.supporters_list() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('total', 0, 'people', '[]'::jsonb);
$$;
revoke execute on function public.supporters_list() from public;
grant execute on function public.supporters_list() to anon, authenticated;
