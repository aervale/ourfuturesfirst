-- Faculty and staff endorse the letter and are listed publicly (April, 2026-12-05). This replaces "get notified"
-- (faculty_notify). Being faculty or staff is checked in two steps, since a university address alone doesn't tell a
-- professor from a student:
--   1. a six-digit code sent to their university email (as before);
--   2. an admin looks the person up by hand (name, title, department, university) and approves the entry.
-- Only approved entries are on the public list. Changing name, title or department after approval sends the entry
-- back for review.
-- NOT YET APPLIED TO LIVE: local only until April says so.

alter table public.supporters add column if not exists approved_at timestamptz;

create or replace function public.supporter_json(p supporters) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('name', p.name, 'title', p.title, 'department', p.department, 'uni', p.uni,
    'verified', p.verified_at is not null, 'approved', p.approved_at is not null, 'token', p.token);
$$;

-- Step 1, from the page: who they are.
create or replace function public.support_start(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare e text := lower(trim(coalesce(p->>'email', ''))); u jsonb; r supporters;
  nm text := left(regexp_replace(trim(coalesce(p->>'name', '')), '\s+', ' ', 'g'), 120);
  ti text := left(regexp_replace(trim(coalesce(p->>'title', '')), '\s+', ' ', 'g'), 120);
  de text := left(regexp_replace(trim(coalesce(p->>'department', '')), '\s+', ' ', 'g'), 120);
begin
  if (select not shown from page_switches where name = 'faculty') then return jsonb_build_object('error', 'closed'); end if;
  if e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 then return jsonb_build_object('error', 'bad_email'); end if;
  if char_length(nm) < 2 or nm !~ '\s' then return jsonb_build_object('error', 'name'); end if;
  if char_length(ti) < 2 then return jsonb_build_object('error', 'title'); end if;
  if not name_ok(nm) or not name_ok(ti) or (de <> '' and not name_ok(de)) then
    return jsonb_build_object('error', 'not_allowed');
  end if;
  u := lookup_uni(e);
  if u is null then return jsonb_build_object('error', 'not_university'); end if;
  perform throttle_check('support', 10, 500);
  insert into supporters (email, name, title, department, statement, dom, uni)
    values (e, nm, ti, de, '', u->>'dom', u->>'name')
    on conflict (email) do update set
      approved_at = case when (supporters.name, supporters.title, supporters.department)
                              is distinct from (excluded.name, excluded.title, excluded.department)
                         then null else supporters.approved_at end,
      name = excluded.name, title = excluded.title, department = excluded.department
    returning * into r;
  return jsonb_build_object('ok', true, 'token', r.token, 'uni', r.uni, 'verified', r.verified_at is not null,
    'approved', r.approved_at is not null);
end $$;
revoke execute on function public.support_start(jsonb) from public;
grant execute on function public.support_start(jsonb) to anon, authenticated;

-- The code email says what happens next.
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
        'Type it on ourfuturesfirst.org to confirm this is your university address. We then check your details, and list you with the faculty and staff who endorse the letter. It works for 24 hours.' || E'\n\n' ||
        'If you didn''t ask for this, you can safely ignore this email.',
      'html',
        '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#FFFFFF;border-radius:10px;">' ||
        '<tr><td style="padding:40px 40px 0 40px;' || g || 'font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#9E1A1A;">Our Futures First</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:30px;line-height:36px;color:#17171A;">Here''s your code</td></tr>' ||
        '<tr><td style="padding:22px 40px 0 40px;' || g || 'font-size:17px;line-height:28px;color:#33333A;">Type this code on the site to confirm this is your university address. We then check your details, and list you with the faculty and staff who endorse the letter.</td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 0 40px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
        '<td align="center" style="padding:18px 30px 18px 40px;border:2px solid #9E1A1A;border-radius:10px;background:#FBF7F2;' || g || 'font-size:40px;line-height:44px;letter-spacing:10px;font-weight:700;color:#9E1A1A;">' || p_code || '</td>' ||
        '</tr></table></td></tr>' ||
        '<tr><td align="center" style="padding:36px 40px 44px 40px;' || g || 'font-size:15px;line-height:24px;color:#55555C;">It works for 24 hours. If you didn''t ask for this, you can safely ignore this email.</td></tr>' ||
        '</table></td></tr></table></body></html>')
  );
  return true;
end $$;
revoke execute on function public.deliver_support_code(text, text, text) from public, anon, authenticated;

-- The public list: email confirmed, approved by an admin, not hidden, no test addresses; by university, then name.
create or replace function public.supporters_list() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (select * from supporters where verified_at is not null and approved_at is not null and not hidden and not is_test_dom(dom))
  select jsonb_build_object('total', (select count(*) from v), 'unis', (select count(distinct dom) from v),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'title', title, 'department', department, 'uni', uni)
                                         order by approved_at desc) from v), '[]'::jsonb))
  where (select shown from page_switches where name = 'faculty');
$$;
revoke execute on function public.supporters_list() from public;
grant execute on function public.supporters_list() to anon, authenticated;

-- Admin page: everyone, with their email; approving one.
create or replace function public.admin_supporters() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'email', email, 'name', name, 'title', title, 'department', department,
    'uni', uni, 'dom', dom, 'verified_at', verified_at,
    'approved_at', approved_at, 'created_at', created_at, 'hidden', hidden) order by created_at desc)
    from supporters), '[]'::jsonb);
end $$;
create or replace function public.admin_set_supporter_approved(p_id uuid, p_approved boolean) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  update supporters set approved_at = case when p_approved then coalesce(approved_at, now()) end where id = p_id and verified_at is not null;
  return found;
end $$;
revoke execute on function public.admin_supporters(), public.admin_set_supporter_approved(uuid, boolean) from public, anon;
grant execute on function public.admin_supporters(), public.admin_set_supporter_approved(uuid, boolean) to authenticated;
