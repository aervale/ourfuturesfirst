-- The confirmation code email, restyled (April, 2026-11-30): "Thanks for expressing your interest!", the code in a
-- box, more room between the parts, the site's red #9E1A1A. Only the email changes; sending and checking don't.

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
        'Thanks for expressing your interest!' || E'\n\n' || 'Your code: ' || p_code || E'\n\n' ||
        'Type it on ourfuturesfirst.org to confirm this is your university address. It works for 24 hours.' || E'\n\n' ||
        'If you didn''t sign up, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:30px;line-height:36px;color:#17171A;">Thanks for expressing your interest!</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to confirm this is your university address.</td></tr>' ||
        -- the code in a box: a centred table cell with a border, so it reads as one thing to copy
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border:2px solid #9E1A1A;border-radius:10px;background:#FBF7F2;font-family:Georgia,''Times New Roman'',serif;font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;font-family:Georgia,''Times New Roman'',serif;font-size:15px;line-height:24px;color:#55555C;">It works for 24 hours' ||
          case when p_uni is not null then ' and counts you for ' || html_escape(p_uni) else '' end ||
          '. If you didn''t sign up, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_confirm_code(text, text, text) from public, anon, authenticated;
