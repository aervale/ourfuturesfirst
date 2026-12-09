-- April, 2026-12-09: the confirmation-code email says "Thanks for signing!" then "Confirm your email by typing this code on the site.",
-- and the code sits on the white panel with no fill behind it. Font unchanged (Menlo/Consolas) unless April picks another.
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
        'Thanks for signing!' || E'\n\n' || 'Confirm your email by typing this code on the site: ' || p_code || E'\n\n' ||
        'It works for 24 hours.' || E'\n\n' ||
        'If you didn''t sign up, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:30px;line-height:36px;color:#17171A;">Thanks for signing!</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:17px;line-height:28px;color:#33333A;">Confirm your email by typing this code on the site.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:0 0 0 10px;font-family:Menlo,Consolas,''Courier New'',monospace;font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;font-variant-numeric:lining-nums tabular-nums;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;font-family:Georgia,''Times New Roman'',serif;font-size:15px;line-height:24px;color:#55555C;">It works for 24 hours' ||
          case when p_uni is not null then ' and counts you for ' || html_escape(p_uni) else '' end ||
          '. If you didn''t sign up, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_confirm_code(text, text, text) from public, anon, authenticated;

-- Sign-in code email: "open your signature" instead of "open your sign-up" (wording only).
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
        'Type it on ourfuturesfirst.org to open your signature. It works for 30 minutes.' || E'\n\n' ||
        'If you didn''t ask to sign in, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:30px;line-height:36px;color:#17171A;">Your sign-in code</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;font-family:Georgia,''Times New Roman'',serif;font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to open your signature.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border-radius:10px;background:#FBF7F2;font-family:Menlo,Consolas,''Courier New'',monospace;font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;font-variant-numeric:lining-nums tabular-nums;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;font-family:Georgia,''Times New Roman'',serif;font-size:15px;line-height:24px;color:#55555C;">It works for 30 minutes. If you didn''t ask to sign in, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_signin_code(text, text) from public, anon, authenticated;
