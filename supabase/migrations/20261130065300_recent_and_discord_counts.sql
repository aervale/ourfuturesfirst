-- Two small public numbers for the page, both totals only.
--
-- recent_signups(): confirmed sign-ups, and universities whose first confirmed sign-up came, in the last `hours` hours,
-- where `hours` is 24 or, while the site is younger than a day, the hours since the first confirmed sign-up. Shown as
-- "+X in the last N hours" under the two big numbers.
create or replace function public.recent_signups() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (select dom, verified_at from signups where verified_at is not null and not is_test_dom(dom)),
       w as (select least(24, greatest(1, ceil(extract(epoch from now() - min(verified_at)) / 3600)))::int h from v)
  select jsonb_build_object(
    'hours', w.h,
    'people', (select count(*) from v where verified_at > now() - make_interval(hours => w.h)),
    'unis', (select count(*) from (select dom from v group by dom having min(verified_at) > now() - make_interval(hours => w.h)) t))
  from w;
$$;
revoke execute on function public.recent_signups() from public;
grant execute on function public.recent_signups() to anon, authenticated;

-- discord_counts(dom): how many people from that university have joined our Discord, and how many in all. Small numbers
-- are withheld (0): a university's count only from 5, the total only from 20, so nobody can be picked out.
create or replace function public.discord_counts(p_dom text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'uni', (select case when count(*) >= 5 then count(*) else 0 end from discord_members where dom = lower(coalesce(p_dom, '')) and not is_test_dom(dom)),
    'total', (select case when count(*) >= 20 then count(*) else 0 end from discord_members where not is_test_dom(dom)));
$$;
revoke execute on function public.discord_counts(text) from public;
grant execute on function public.discord_counts(text) to anon, authenticated;
