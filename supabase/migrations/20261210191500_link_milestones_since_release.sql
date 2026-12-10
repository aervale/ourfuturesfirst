-- David, 2026-12-10: link milestone DMs fire again for reach counted since the release.
-- Reach has been counted from the release since 2026-12-09 (reach_from_launch), so everyone's count started again
-- from zero, but link_milestones kept one row per (person, threshold): anyone who had crossed 5, 10, ... during the
-- interest phase could never get that threshold's DM again. Rows now belong to a period, so the earlier ones no
-- longer stand in the way. signups_milestone() is unchanged: its insert takes the default (since the release).
alter table public.link_milestones add column if not exists since_release boolean not null default true;
update public.link_milestones set since_release = false where crossed_at < public.reach_start();
alter table public.link_milestones drop constraint link_milestones_pkey;
alter table public.link_milestones add primary key (signup_id, n, since_release);

-- Only future milestones (David): thresholds a link has already passed since the release, whose DM was held back
-- by an earlier row, are recorded as skipped and never sent.
insert into public.link_milestones (signup_id, n, skipped)
select t.id, m.n, true
from (select s.id, public.link_downstream(s.ref) c from public.signups s
      where s.verified_at is not null and s.ref <> '' and not public.is_test_dom(s.dom)) t
cross join lateral generate_series(5, greatest(t.c, 4)::int) m(n)
where public.is_milestone(m.n)
on conflict do nothing;
