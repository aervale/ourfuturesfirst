-- Discord members who joined the server before their site sign-up was confirmed have no signup_id (the bot links it
-- only at join time), so the milestone posts treated them as not in the Discord: no @mention, no DMs (April, 12-06).
-- Match a sign-up to its Discord member by the link or, failing that, by the same email.
create or replace function public.discord_id_of(p_signup uuid)
returns text language sql stable security definer set search_path = public as $$
  select m.discord_id from discord_members m join signups s on s.id = p_signup
  where m.signup_id = s.id or lower(m.email) = lower(s.email)
  order by (m.signup_id = s.id) desc nulls last limit 1;
$$;
revoke all on function public.discord_id_of(uuid) from public, anon, authenticated;
grant execute on function public.discord_id_of(uuid) to service_role;

create or replace function public.uni_top_sharers(p_dom text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'discord_id', t.discord_id, 'same', t.same, 'other', t.other) order by t.same + t.other desc, t.first), '[]'::jsonb)
  from (select case when s.show_name and not s.name_hidden then split_part(trim(s.name), ' ', 1) else '' end name,
               discord_id_of(s.id) discord_id,
               count(*) filter (where j.dom = s.dom) same, count(*) filter (where j.dom <> s.dom) other, min(s.verified_at) first
        from signups s join signups j on j.ref_by = s.ref and s.ref <> '' and j.verified_at is not null and not is_test_dom(j.dom)
        where s.dom = p_dom and s.verified_at is not null
          and ((s.show_name and not s.name_hidden and trim(s.name) <> '') or discord_id_of(s.id) is not null)
        group by s.id order by count(*) desc, min(s.verified_at) limit 3) t;
$$;
revoke all on function public.uni_top_sharers(text) from public, anon, authenticated;
grant execute on function public.uni_top_sharers(text) to service_role;

-- Everything waiting to be posted, marked as posted in the same step so two calls never post twice.
create or replace function public.claim_updates()
returns table (kind text, dom text, uni text, n int, channel_id text, top jsonb, unis int, discord_id text, first_name text, ref text)
language sql security definer set search_path = public as $$
  with m as (
    update uni_milestones m set posted_at = now()
    where m.posted_at is null and not m.skipped
    returning 'milestone'::text kind, m.dom,
      coalesce((select d.uni from discord_unis d where d.dom = m.dom), m.uni) uni,  -- the campus channel's (shorter) name when there is one
      m.n, (select d.channel_id from discord_unis d where d.dom = m.dom) channel_id,
      uni_top_sharers(m.dom) top,
      (select count(distinct s.dom)::int from signups s where s.verified_at is not null and not is_test_dom(s.dom)) unis,
      null::text discord_id, null::text first_name, null::text ref),
  l as (
    update link_milestones l set posted_at = now()
    where l.posted_at is null and not l.skipped
    returning 'link'::text kind, null::text dom, null::text uni, l.n, null::text channel_id, null::jsonb top, null::int unis,
      (select x.id from (select discord_id_of(l.signup_id) id) x
         where not exists (select 1 from discord_dm_optouts o where o.discord_id = x.id)) discord_id,
      (select split_part(trim(s.name), ' ', 1) from signups s where s.id = l.signup_id) first_name,
      (select s.ref from signups s where s.id = l.signup_id) ref),
  r as (
    update recaps r set posted_at = now() where r.posted_at is null
    returning 'recap'::text kind, null::text dom, null::text uni, r.n, null::text channel_id, null::jsonb top, r.new_unis unis,
      null::text discord_id, null::text first_name, null::text ref)
  select * from m union all select * from l union all select * from r;
$$;
revoke all on function public.claim_updates() from public, anon, authenticated;
grant execute on function public.claim_updates() to service_role;
