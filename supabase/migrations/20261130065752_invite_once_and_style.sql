-- Invitations: one per inbox, ever, and an email in the same style as the confirmation email.
--
-- 1. "Never again" no longer depends on the invites table, whose rows go when the person who sent them removes their
--    sign-up. Every address we email an invitation to is recorded in invite_sent as a SHA-256 hash of its cleaned-up
--    form (email_key: lower case, no "+tag", and for Gmail no dots), and nothing in invite_sent is ever deleted. An
--    address whose hash is there is never invited again, by anyone. The same cleaned-up form is used against sign-ups
--    and opt-outs, so friend+x@gmail.com and f.riend@gmail.com count as friend@gmail.com.
-- 2. The email: "<Full name> (<University>) thought you might want to hear about this.", the letter in two
--    sentences, an "Add your voice" button, and a closing line. Same fonts, colours and layout as the confirmation
--    email (supabase/templates/confirm.html). No unsubscribe link in the text, since there is never a second email;
--    the List-Unsubscribe header stays for mail providers.

create or replace function public.email_key(p_email text) returns text
language sql immutable set search_path = public as $$
  with p as (select lower(trim(coalesce(p_email, ''))) e),
       q as (select split_part(split_part(e, '@', 1), '+', 1) l,
                    case split_part(e, '@', 2) when 'googlemail.com' then 'gmail.com' else split_part(e, '@', 2) end d from p)
  select case when d = 'gmail.com' then replace(l, '.', '') else l end || '@' || d from q;
$$;
create or replace function public.invite_hash(p_email text) returns bytea
language sql immutable set search_path = public, extensions as $$
  select extensions.digest(email_key(p_email), 'sha256');
$$;

create table if not exists public.invite_sent (
  h  bytea primary key,
  at timestamptz not null default now()
);
alter table public.invite_sent enable row level security;
revoke all on table public.invite_sent from anon, authenticated;
-- everyone already sent an invitation
insert into public.invite_sent (h) select distinct invite_hash(email::text) from public.invites
  where sent_at is not null and request_id is not null on conflict do nothing;

create or replace function public.send_invites_unlimited(p_token uuid, p_emails text[], p_named boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r signups; have int; added int := 0; e text; sent text[] := '{}'; skipped text[] := '{}'; over text[] := '{}';
begin
  select * into r from signups where edit_token = p_token;
  if not found then raise exception 'not_found'; end if;
  if r.verified_at is null then raise exception 'not_confirmed'; end if;
  select count(*) into have from invites where signup_id = r.id;
  foreach e in array coalesce(p_emails, '{}') loop
    e := lower(trim(e));
    continue when e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 or e = lower(r.email::text) or e = any(sent || skipped || over);
    -- one invitation per inbox, ever (see invite_sent); none to people who signed up or asked us not to email them
    if exists (select 1 from invite_sent x where x.h = invite_hash(e))
       or exists (select 1 from invites x where email_key(x.email::text) = email_key(e))
       or exists (select 1 from signups x where email_key(x.email::text) = email_key(e))
       or exists (select 1 from email_optout x where email_key(x.email::text) = email_key(e)) then
      skipped := skipped || e;
      continue;
    end if;
    if have + added >= 20 then over := over || e; continue; end if;
    insert into invites (signup_id, email, named) values (r.id, e, coalesce(p_named, true)) on conflict do nothing;
    if found then added := added + 1; sent := sent || e; else skipped := skipped || e; end if;
  end loop;
  return jsonb_build_object('added', added, 'skipped', cardinality(skipped), 'total', have + added, 'limit', 20,
    'sent', to_jsonb(sent), 'skipped_emails', to_jsonb(skipped), 'over', to_jsonb(over));
end $$;
revoke execute on function public.send_invites_unlimited(uuid, text[], boolean) from public, anon, authenticated;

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
    '<tr><td style="padding:16px 36px 0 36px;' || f || 'font-size:17px;line-height:27px;color:#33333A;"><p style="' || pr || '">Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.</p></td></tr>' ||
    '<tr><td align="center" style="padding:30px 36px 0 36px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
    '<td bgcolor="#A22C29" align="center" style="border-radius:10px;"><a href="' || replace(link, '&', '&amp;') || '" style="display:inline-block;min-width:220px;padding:18px 44px;' || f || 'font-size:16px;font-weight:600;letter-spacing:2.5px;text-transform:uppercase;color:#FFFFFF;text-decoration:none;border-radius:10px;text-align:center;">Add your voice</a></td>' ||
    '</tr></table></td></tr>' ||
    '<tr><td align="center" style="padding:24px 36px 32px 36px;text-align:center;' || f || 'font-size:15px;line-height:23px;color:#55555C;"><p style="' || pr || '">You got this email because ' ||
      case when who <> '' then html_escape(who) else 'someone' end ||
      ' entered your address on ourfuturesfirst.org. We will not email you again unless you sign up yourself, even if others choose to share this with you.</p></td></tr>' ||
    '</table></td></tr></table></body></html>';
  txt :=
    head || E'\n\n' ||
    'Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. ' ||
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
