-- Faculty list order (April, 2026-12-14): best-known endorsers first. `priority` is set by hand from the
-- "Master Faculty Outreach" sheet (lower = higher on the list); anyone without one follows, newest approved first.
alter table public.supporters add column if not exists priority int;

create or replace function public.supporters_list() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (select * from supporters where verified_at is not null and approved_at is not null and not hidden and not is_test_dom(dom))
  select jsonb_build_object('total', (select count(*) from v), 'unis', (select count(distinct dom) from v),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'title', title, 'department', department, 'uni', uni)
                                         order by priority nulls last, approved_at desc) from v), '[]'::jsonb))
  where (select shown from page_switches where name = 'faculty');
$$;
revoke execute on function public.supporters_list() from public;
grant execute on function public.supporters_list() to anon, authenticated;
