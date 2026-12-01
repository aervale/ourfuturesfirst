-- The invitation email says the letter is on pacing AI development, matching the headline and share text (the
-- old wording was "regulating the development of AI"). Nothing else in the email changes.

create or replace function public.send_invite_email(p_id uuid) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  i invites; s signups; k text; who text; head text; link text; unsub text; body text; txt text; rid bigint; to_ text; claimed bytea;
  f text := 'font-family:Georgia,''Times New Roman'',serif;';
  pr text := 'margin:0;font:inherit;color:inherit;letter-spacing:inherit;text-transform:inherit;line-height:inherit;';
begin
  select * into i from invites where id = p_id;
  if not found or i.sent_at is not null then return false; end if;
  -- never to someone who has signed up or opted out
  if exists (select 1 from signups x where email_key(x.email::text) = email_key(i.email::text))
     or exists (select 1 from email_optout x where email_key(x.email::text) = email_key(i.email::text)) then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  -- an invitation to a test address goes to that domain's inbox; with none set, it is skipped
  to_ := mail_to(i.email::text);
  if to_ is null then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return false; end if;
  -- one per inbox, ever: claim the address just before sending; if another invitation already claimed it, this one is skipped
  insert into invite_sent (h) values (invite_hash(i.email::text)) on conflict do nothing returning h into claimed;
  if claimed is null then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  select * into s from signups where id = i.signup_id;
  -- the sender's full name, or no name at all: only if they chose to be named, and only if it passes the same screen
  -- as the public list
  who := case when i.named and s.name <> '' and name_ok(s.name) then regexp_replace(trim(s.name), '\s+', ' ', 'g') else '' end;
  head := case when who <> '' then who || ' (' || s.uni || ')' else 'Someone at ' || s.uni end || ' thought you might want to hear about this.';
  link := 'https://ourfuturesfirst.org/?r=' || s.ref || '&s=e';
  unsub := 'https://ourfuturesfirst.org/?unsub=' || unsub_key(i.email::text);
  body :=
    '<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light"></head>' ||
    '<body style="margin:0;padding:0;background:#F4F3EE;">' ||
    '<div style="display:none;max-height:0;overflow:hidden;color:#F4F3EE;">Students are writing an open letter on AI and want your voice in it.</div>' ||
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
    '<tr><td style="padding:28px 36px 0 36px;' || f || 'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#A22C29;"><p style="' || pr || '">Our Futures First</p></td></tr>' ||
    '<tr><td style="padding:14px 36px 0 36px;' || f || 'font-size:24px;font-weight:500;line-height:31px;color:#17171A;"><h1 style="' || pr || '">' || html_escape(head) || '</h1></td></tr>' ||
    '<tr><td style="padding:16px 36px 0 36px;' || f || 'font-size:17px;line-height:27px;color:#33333A;"><p style="' || pr || '">Students at U.S. universities are writing an open letter on pacing AI development, and we want as many voices as possible in it. Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.</p></td></tr>' ||
    '<tr><td align="center" style="padding:30px 36px 0 36px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
    '<td bgcolor="#A22C29" align="center" style="border-radius:10px;"><a href="' || replace(link, '&', '&amp;') || '" style="display:inline-block;min-width:220px;padding:18px 44px;' || f || 'font-size:16px;font-weight:600;letter-spacing:2.5px;text-transform:uppercase;color:#FFFFFF;text-decoration:none;border-radius:10px;text-align:center;">Add your voice</a></td>' ||
    '</tr></table></td></tr>' ||
    '<tr><td align="center" style="padding:24px 36px 32px 36px;text-align:center;' || f || 'font-size:15px;line-height:23px;color:#55555C;"><p style="' || pr || '">You got this email because ' ||
      case when who <> '' then html_escape(who) else 'someone' end ||
      ' entered your address on ourfuturesfirst.org. We will not email you again unless you sign up yourself, even if others choose to share this with you.</p></td></tr>' ||
    '</table></td></tr></table></body></html>';
  txt :=
    head || E'\n\n' ||
    'Students at U.S. universities are writing an open letter on pacing AI development, and we want as many voices as possible in it. ' ||
    'Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.' || E'\n\n' ||
    'Add your voice: ' || link || E'\n\n' ||
    'You got this email because ' || case when who <> '' then who else 'someone' end || ' entered your address on ourfuturesfirst.org. ' ||
    'We will not email you again unless you sign up yourself, even if others choose to share this with you.';
  select net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <invites@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(to_),
      'subject', case when who <> '' then who || ' invited you to help write an open letter on AI' else 'You''re invited to help write an open letter on AI' end,
      'headers', jsonb_build_object('List-Unsubscribe', '<' || unsub || '>'),
      'html', body,
      'text', txt)
  ) into rid;
  update invites set sent_at = now(), request_id = rid where id = p_id;
  return true;
end $$;
revoke execute on function public.send_invite_email(uuid) from public, anon, authenticated;
