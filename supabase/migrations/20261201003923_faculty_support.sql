-- Faculty and staff show their support for the letter instead of signing it (David, 2026-11-30). They give their name,
-- title, department and university email, and can add a short statement. Once they confirm the email with a six-digit
-- code (sent the same way as the sign-up code, through the send-code function's bot check), they are listed publicly
-- with their title and university, and counted. Being listed is the point, so there is no option to hide one's name.
-- The whole thing is behind the page switch `faculty` (starts off; turned on when the letter is out). Admins can hide
-- an entry. Test addresses can go through it but are never listed or counted.

create table if not exists public.supporters (
  id          uuid primary key default gen_random_uuid(),
  token       uuid not null unique default gen_random_uuid(),
  email       citext not null unique,
  name        text not null,
  title       text not null,
  department  text not null default '',
  statement   text not null default '',
  dom         text not null,
  uni         text not null,
  created_at  timestamptz not null default now(),
  verified_at timestamptz,
  hidden      boolean not null default false
);
alter table public.supporters enable row level security;
revoke all on table public.supporters from anon, authenticated;

create table if not exists public.support_codes (
  supporter_id uuid primary key references public.supporters(id) on delete cascade,
  code_hash    text not null,
  sent_at      timestamptz not null default now(),
  sends        int not null default 1,
  day          date not null default current_date,
  tries        int not null default 0
);
alter table public.support_codes enable row level security;
revoke all on table public.support_codes from anon, authenticated;

alter table public.page_switches drop constraint page_switches_name_check;
alter table public.page_switches add constraint page_switches_name_check check (name in ('ticker', 'results', 'who', 'sharing', 'letter', 'about', 'list', 'discord', 'discord_count', 'countdown', 'faculty'));
insert into public.page_switches (name, shown) values ('faculty', false) on conflict (name) do nothing;

-- What a supporter looks like on the page
create or replace function public.supporter_json(p supporters) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('name', p.name, 'title', p.title, 'department', p.department, 'uni', p.uni,
    'statement', p.statement, 'verified', p.verified_at is not null, 'token', p.token);
$$;

-- Step 1, from the page: who they are. Returns a token the page keeps, to ask for the code and to confirm it.
create or replace function public.support_start(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text := lower(trim(coalesce(p->>'email', ''))); u jsonb; r supporters;
  nm text := left(regexp_replace(trim(coalesce(p->>'name', '')), '\s+', ' ', 'g'), 120);
  ti text := left(regexp_replace(trim(coalesce(p->>'title', '')), '\s+', ' ', 'g'), 120);
  de text := left(regexp_replace(trim(coalesce(p->>'department', '')), '\s+', ' ', 'g'), 120);
  st text := left(trim(coalesce(p->>'statement', '')), 400);
begin
  if (select not shown from page_switches where name = 'faculty') then return jsonb_build_object('error', 'closed'); end if;
  if e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 then return jsonb_build_object('error', 'bad_email'); end if;
  if char_length(nm) < 2 or nm !~ '\s' then return jsonb_build_object('error', 'name'); end if;
  if char_length(ti) < 2 then return jsonb_build_object('error', 'title'); end if;
  -- the same screen as names on the public list
  if not name_ok(nm) or not name_ok(ti) or (de <> '' and not name_ok(de)) or (st <> '' and not name_ok(st)) then
    return jsonb_build_object('error', 'not_allowed');
  end if;
  u := lookup_uni(e);
  if u is null then return jsonb_build_object('error', 'not_university'); end if;
  perform throttle_check('support', 10, 500);
  insert into supporters (email, name, title, department, statement, dom, uni)
    values (e, nm, ti, de, st, u->>'dom', u->>'name')
    on conflict (email) do update set name = excluded.name, title = excluded.title, department = excluded.department,
      statement = excluded.statement
    returning * into r;
  return jsonb_build_object('ok', true, 'token', r.token, 'uni', r.uni, 'verified', r.verified_at is not null);
end $$;
revoke execute on function public.support_start(jsonb) from public;
grant execute on function public.support_start(jsonb) to anon, authenticated;

-- The code email, in the same style as the sign-up code email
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
        'Thank you for your support!' || E'\n\n' || 'Your code: ' || p_code || E'\n\n' ||
        'Type it on ourfuturesfirst.org to confirm this is your university address, and you''ll be listed with the letter''s supporters. It works for 24 hours.' || E'\n\n' ||
        'If you didn''t ask for this, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;' || g || 'font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:30px;line-height:36px;color:#17171A;">Thank you for your support!</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to confirm this is your university address, and you''ll be listed with the letter''s supporters.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border:2px solid #9E1A1A;border-radius:10px;background:#FBF7F2;' || g || 'font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;' || g || 'font-size:15px;line-height:24px;color:#55555C;">It works for 24 hours. If you didn''t ask for this, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_support_code(text, text, text) from public, anon, authenticated;

-- Step 2, through the send-code function only (after Cloudflare's bot check): make and email the code.
-- Same limits as sign-up codes: one every 30 seconds, 10 a day, 8 an hour per address, 600 an hour in all.
create or replace function public.send_support_code(p_token uuid) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare r supporters; c support_codes; code text;
begin
  select * into r from supporters where token = p_token;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  if r.verified_at is not null then return jsonb_build_object('ok', true, 'verified', true); end if;
  select * into c from support_codes where supporter_id = r.id;
  if found and c.sent_at > now() - interval '30 seconds' then return jsonb_build_object('error', 'slow_down'); end if;
  if found and c.day = current_date and c.sends >= 10 then return jsonb_build_object('error', 'slow_down'); end if;
  delete from confirm_sends where at < now() - interval '1 day';
  if (not is_test_email(r.email::text) and (select count(*) from confirm_sends where email = r.email::text and at > now() - interval '1 hour') >= 8)
     or (select count(*) from confirm_sends where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;
  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into support_codes (supporter_id, code_hash) values (r.id, discord_code_hash(r.id::text, code))
    on conflict (supporter_id) do update set code_hash = excluded.code_hash, sent_at = now(), tries = 0,
      sends = case when support_codes.day = current_date then support_codes.sends + 1 else 1 end, day = current_date;
  insert into confirm_sends (email) values (r.email::text);
  if not deliver_support_code(mail_to(r.email::text), code, r.uni) then return jsonb_build_object('error', 'mail_off'); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke execute on function public.send_support_code(uuid) from public, anon, authenticated;
grant execute on function public.send_support_code(uuid) to service_role;

-- Step 3, from the page: the code. Right: they're listed.
create or replace function public.confirm_support(p_token uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare r supporters; c support_codes; given text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
begin
  select * into r from supporters where token = p_token;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  if r.verified_at is null then
    select * into c from support_codes where supporter_id = r.id;
    if not found or c.sent_at < now() - interval '24 hours' then return jsonb_build_object('error', 'expired'); end if;
    if c.tries >= 5 then return jsonb_build_object('error', 'too_many'); end if;
    if c.code_hash <> discord_code_hash(r.id::text, given) then
      update support_codes set tries = tries + 1 where supporter_id = r.id;
      return jsonb_build_object('error', 'wrong', 'left', 4 - c.tries);
    end if;
    update supporters set verified_at = now() where id = r.id returning * into r;
    delete from support_codes where supporter_id = r.id;
  end if;
  return jsonb_build_object('supporter', supporter_json(r));
end $$;
revoke execute on function public.confirm_support(uuid, text) from public;
grant execute on function public.confirm_support(uuid, text) to anon, authenticated;

-- The public list: confirmed, not hidden, no test addresses; newest first.
create or replace function public.supporters_list() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (select * from supporters where verified_at is not null and not hidden and not is_test_dom(dom))
  select jsonb_build_object('total', (select count(*) from v),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'title', title, 'department', department, 'uni', uni, 'statement', statement)
                                         order by verified_at desc) from v), '[]'::jsonb))
  where (select shown from page_switches where name = 'faculty');
$$;
revoke execute on function public.supporters_list() from public;
grant execute on function public.supporters_list() to anon, authenticated;

-- Admin page: everyone, confirmed or not, with their email; and hiding one from the public list.
create or replace function public.admin_supporters() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'email', email, 'name', name, 'title', title, 'department', department,
    'uni', uni, 'dom', dom, 'statement', statement, 'verified_at', verified_at, 'created_at', created_at, 'hidden', hidden) order by created_at desc)
    from supporters), '[]'::jsonb);
end $$;
create or replace function public.admin_set_supporter_hidden(p_id uuid, p_hidden boolean) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  update supporters set hidden = p_hidden where id = p_id;
  return found;
end $$;
revoke execute on function public.admin_supporters(), public.admin_set_supporter_hidden(uuid, boolean) from public, anon;
grant execute on function public.admin_supporters(), public.admin_set_supporter_hidden(uuid, boolean) to authenticated;
