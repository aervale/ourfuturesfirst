-- Local test mode for launch day (April, 2026-12-08). Run against the LOCAL database only, after the launch migration:
--   docker exec -i supabase_db_uni_open_letter psql -U postgres -d postgres < supabase/launch-dev.sql
-- Nothing here sends mail: the launch email is written to dev_launch_mail and read back by tools/launch.html.
create table if not exists public.dev_launch_mail (at timestamptz not null default now(), signup_id uuid, to_addr text, name text, uni text, subject text, html text, link text);

-- replaces the live send_launch_emails: same picking and marking, but the emails are kept instead of sent
create or replace function public.send_launch_emails(p_max integer default 100, p_test boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
begin raise exception 'local database: use dev_launch_send'; end $$;

create or replace function public.dev_launch_send(p_max integer, p_site text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer; n_left integer;
begin
  if not launched() then return jsonb_build_object('error', 'not_launched'); end if;
  with pick as (select s.id from signups s where s.verified_at is not null
                  and not exists (select 1 from launch_mail m where m.signup_id = s.id) and not exists (select 1 from signatures g where g.signup_id = s.id)
                order by is_test_dom(s.dom) desc, s.verified_at limit greatest(p_max, 1) for update of s skip locked),
       made as (insert into launch_mail (signup_id) select id from pick returning signup_id, sign_key),
       put as (insert into dev_launch_mail (signup_id, to_addr, name, uni, subject, html, link)
               select s.id, s.email::text, s.name, s.uni, e ->> 'subject', e ->> 'html', p_site || '/?sign=' || made.sign_key
               from made join signups s on s.id = made.signup_id, lateral launch_email(s, made.sign_key, p_site) e returning 1)
  select count(*) into n from put;
  select count(*) into n_left from signups s where s.verified_at is not null
    and not exists (select 1 from launch_mail m where m.signup_id = s.id) and not exists (select 1 from signatures g where g.signup_id = s.id);
  return jsonb_build_object('sent', n, 'left', n_left);
end $$;

create or replace function public.dev_launch_state() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('launched', launched(),
    'confirmed', (select count(*) from signups s where s.verified_at is not null and not exists (select 1 from signatures g where g.signup_id = s.id and g.signed_at = s.verified_at)),
    'emailed', (select count(*) from launch_mail),
    'signed', (select count(*) from signatures),
    'new', (select count(*) from signatures g join signups s on s.id = g.signup_id where g.signed_at = s.verified_at),
    'comments', (select count(*) from signatures where comment <> ''),
    'unis', (select count(distinct s.dom) from signatures g join signups s on s.id = g.signup_id));
$$;

create or replace function public.dev_launch_mails(p_search text default '') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(t) order by t.signed, t.test desc, t.at desc), '[]'::jsonb)
  from (select m.at, m.to_addr, m.name, m.uni, m.subject, m.html, m.link, (g.signup_id is not null) signed, is_test_email(m.to_addr) test
        from dev_launch_mail m left join signatures g on g.signup_id = m.signup_id
        where p_search = '' or m.to_addr ilike '%' || p_search || '%' or m.name ilike '%' || p_search || '%' or m.uni ilike '%' || p_search || '%'
        order by (g.signup_id is not null), is_test_email(m.to_addr) desc, m.at desc limit 25) t;
$$;

-- p_n people who were sent the email open it and are signed, a third of them leaving a comment
create or replace function public.dev_launch_open(p_n integer) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer;
  notes text[] := array['I want a say in the world I graduate into.', 'My whole field could change before I finish my degree.',
    'Slowing down is not the same as stopping.', 'Signed for my younger siblings.', 'We should understand these systems before we scale them.',
    'This is the first petition I have ever signed.', 'Because nobody asked us.'];
begin
  if not launched() then return jsonb_build_object('error', 'not_launched'); end if;
  insert into signatures (signup_id, signed_at, comment)
  select s.id, now() - random() * interval '50 seconds', case when random() < 0.33 then notes[1 + floor(random() * array_length(notes, 1))::int] else '' end
  from signups s join launch_mail m on m.signup_id = s.id
  where not is_test_dom(s.dom) and not exists (select 1 from signatures g where g.signup_id = s.id)
  order by random() limit greatest(p_n, 0);
  get diagnostics n = row_count;
  return jsonb_build_object('signed', n);
end $$;

-- back to the day before: switch off, no signatures, no comments, no emails made
create or replace function public.dev_launch_reset() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  update page_switches set shown = false, changed_at = now(), changed_by = 'local test mode' where name = 'launch';
  delete from signatures where signup_id is not null;
  delete from launch_mail where signup_id is not null;
  delete from dev_launch_mail where at is not null;
  return dev_launch_state();
end $$;
grant execute on function public.dev_launch_send(integer, text), public.dev_launch_state(), public.dev_launch_mails(text), public.dev_launch_open(integer), public.dev_launch_reset() to anon, authenticated;

-- someone who confirmed before launch and has not signed, to look at the page as them (tools/launch.html)
create or replace function public.dev_launch_person() returns jsonb
language sql security definer set search_path = public as $$
  select jsonb_build_object('token', s.edit_token, 'name', s.name, 'uni', s.uni)
  from signups s where s.verified_at is not null and not is_test_dom(s.dom) and not exists (select 1 from signatures g where g.signup_id = s.id)
  order by random() limit 1;
$$;
grant execute on function public.dev_launch_person() to anon, authenticated;
