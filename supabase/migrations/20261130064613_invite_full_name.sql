-- Invitations carry the sender's full name, or no name at all (never just a first name). Only the name line changes.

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
  -- the sender's full name, or no name at all: only if they chose to be named, and only if it passes the same screen
  -- as the public list
  who := case when i.named and s.name <> '' and name_ok(s.name) then regexp_replace(trim(s.name), '\s+', ' ', 'g') else '' end;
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
