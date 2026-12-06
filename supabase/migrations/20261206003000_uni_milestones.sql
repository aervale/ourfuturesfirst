-- Bot posts in Discord's #updates (threads only):
--  * when a university crosses 5, 10, 20, 50, 100, 200, 500, 1000, ... confirmed sign-ups (the 1-2-5 pattern from 5
--    on), also in that university's campus channel with its top 3 sharers. Counted like the site's public counts: confirmed, by email
--    domain, test addresses never. Each threshold is posted once per university, ever.
--  * a new university's first confirmed sign-up (stored as threshold 1), in #updates only.
--  * a DM (with a "Turn off these messages" button) to someone whose link's downstream (everyone who signed up from
--    it, from those people's links, and so on) crosses the same thresholds, if they're a verified Discord member.
--  * how many people and new universities signed up in the last 24 hours, at 12 PM, 6 PM and 12 AM Eastern (skipped when it's 0).
--
-- Each post is first a row here (uni_milestones, recaps); then the discord-milestones function is poked and posts
-- every row not yet posted (claim_updates marks them posted in the same step). The poke carries nothing, so
-- anyone calling the function can only make it post what's already waiting here.

create table if not exists public.uni_milestones (
  dom text not null,
  n int not null,
  uni text not null,
  crossed_at timestamptz not null default now(),
  posted_at timestamptz,                    -- set when the function claims it
  skipped boolean not null default false,   -- crossed before this existed: recorded, never posted
  primary key (dom, n)
);
alter table public.uni_milestones enable row level security;

create table if not exists public.link_milestones (
  signup_id uuid not null references public.signups(id) on delete cascade,
  n int not null,
  crossed_at timestamptz not null default now(),
  posted_at timestamptz,
  skipped boolean not null default false,
  primary key (signup_id, n)
);
alter table public.link_milestones enable row level security;

-- Pressed "Turn off these messages" under a milestone DM.
create table if not exists public.discord_dm_optouts (
  discord_id text primary key,
  created_at timestamptz not null default now()
);
alter table public.discord_dm_optouts enable row level security;

create or replace function public.discord_dm_optout(p_discord_id text)
returns void language sql security definer set search_path = public as $$
  insert into discord_dm_optouts (discord_id) values (p_discord_id) on conflict do nothing;
$$;
revoke all on function public.discord_dm_optout(text) from public, anon, authenticated;
grant execute on function public.discord_dm_optout(text) to service_role;

create table if not exists public.recaps (
  slot timestamptz primary key,             -- the hour it's for
  n int not null,
  new_unis int not null default 0,          -- universities whose first sign-up was in those 24 hours
  posted_at timestamptz
);
alter table public.recaps enable row level security;

create or replace function public.is_milestone(p_n bigint)
returns boolean language sql immutable as $$
  select p_n >= 5 and rtrim(p_n::text, '0') in ('1', '2', '5');
$$;

create or replace function public.poke_discord_updates()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(
    url := 'https://pexnchjiphwyftvhykih.supabase.co/functions/v1/discord-milestones',
    headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb);
end $$;

create or replace function public.link_downstream(p_ref text)
returns bigint language sql stable security definer set search_path = public as $$
  with recursive d as (
    select x.ref, x.verified_at, x.dom from signups x where p_ref <> '' and x.ref_by = p_ref
    union select x.ref, x.verified_at, x.dom from signups x join d on x.ref_by = d.ref and x.ref <> '')
  select count(*) from d where verified_at is not null and not is_test_dom(dom);
$$;
revoke all on function public.link_downstream(text) from public, anon, authenticated;
grant execute on function public.link_downstream(text) to service_role;

create or replace function public.signups_milestone()
returns trigger language plpgsql security definer set search_path = public as $$
declare n bigint; up record; poke boolean := false;
begin
  if new.verified_at is null or (tg_op = 'UPDATE' and old.verified_at is not null) or is_test_dom(new.dom) then
    return null;
  end if;
  select count(*) into n from signups where dom = new.dom and verified_at is not null;
  if n = 1 or is_milestone(n) then
    insert into uni_milestones (dom, n, uni) values (new.dom, n, new.uni) on conflict do nothing;
    poke := poke or found;
  end if;
  -- Everyone up the chain of links this person came through.
  for up in
    with recursive a as (
      select s.id, s.ref, s.ref_by, 1 depth from signups s where new.ref_by <> '' and s.ref = new.ref_by
      union select s.id, s.ref, s.ref_by, a.depth + 1 from signups s join a on a.ref_by <> '' and s.ref = a.ref_by where a.depth < 50)
    select distinct id, ref from a
  loop
    n := link_downstream(up.ref);
    if is_milestone(n) then
      insert into link_milestones (signup_id, n) values (up.id, n) on conflict do nothing;
      poke := poke or found;
    end if;
  end loop;
  if poke then perform poke_discord_updates(); end if;
  return null;
exception when others then
  return null;  -- never let a Discord post get in the way of confirming
end $$;

drop trigger if exists signups_milestone on public.signups;
create trigger signups_milestone after insert or update of verified_at on public.signups
  for each row execute function public.signups_milestone();

-- Run every hour by pg_cron; only does something at 0, 12 and 18 o'clock in New York (so daylight saving is handled).
create or replace function public.queue_recap()
returns void language plpgsql security definer set search_path = public as $$
declare n int; u int;
begin
  if extract(hour from now() at time zone 'America/New_York') not in (0, 12, 18) then return; end if;
  select count(*) into n from signups
  where verified_at > now() - interval '24 hours' and not is_test_dom(dom);
  if n = 0 then return; end if;
  select count(*) into u from (select dom from signups where verified_at is not null and not is_test_dom(dom)
    group by dom having min(verified_at) > now() - interval '24 hours') t;
  insert into recaps (slot, n, new_unis) values (date_trunc('hour', now()), n, u) on conflict do nothing;
  if found then perform poke_discord_updates(); end if;
end $$;

-- The campus post's leaderboard: the university's top 3 sharers by confirmed people who signed up from their link,
-- split into the same university and elsewhere. Someone in the Discord is @mentioned (even if anonymous on the
-- site, David 12-06); anyone else is named by first name, and only if they show their name on the site's list.
create or replace function public.uni_top_sharers(p_dom text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'discord_id', t.discord_id, 'same', t.same, 'other', t.other) order by t.same + t.other desc, t.first), '[]'::jsonb)
  from (select case when s.show_name and not s.name_hidden then split_part(trim(s.name), ' ', 1) else '' end name,
               (select m.discord_id from discord_members m where m.signup_id = s.id limit 1) discord_id,
               count(*) filter (where j.dom = s.dom) same, count(*) filter (where j.dom <> s.dom) other, min(s.verified_at) first
        from signups s join signups j on j.ref_by = s.ref and s.ref <> '' and j.verified_at is not null and not is_test_dom(j.dom)
        where s.dom = p_dom and s.verified_at is not null
          and ((s.show_name and not s.name_hidden and trim(s.name) <> '') or exists (select 1 from discord_members m where m.signup_id = s.id))
        group by s.id order by count(*) desc, min(s.verified_at) limit 3) t;
$$;
revoke all on function public.uni_top_sharers(text) from public, anon, authenticated;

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
      (select dm.discord_id from discord_members dm where dm.signup_id = l.signup_id
         and not exists (select 1 from discord_dm_optouts o where o.discord_id = dm.discord_id) limit 1) discord_id,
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
grant execute on function public.uni_top_sharers(text) to service_role;
revoke all on function public.queue_recap() from public, anon, authenticated;
revoke all on function public.poke_discord_updates() from public, anon, authenticated;

create extension if not exists pg_cron;
select cron.schedule('discord-recap', '0 * * * *', 'select public.queue_recap()');

-- Thresholds already crossed (David, 2026-12-05): recorded as skipped and never posted anywhere; only new ones are.
insert into public.uni_milestones (dom, n, uni, skipped)
select t.dom, m.n, t.uni, true
from (select dom, min(uni) uni, count(*) c from public.signups
      where verified_at is not null and not public.is_test_dom(dom) group by dom) t
cross join lateral generate_series(1, t.c::int) m(n)
where m.n = 1 or public.is_milestone(m.n)
on conflict do nothing;

-- Links' downstream milestones already crossed: skipped too, no DMs for them.
insert into public.link_milestones (signup_id, n, skipped)
select t.id, m.n, true
from (select s.id, public.link_downstream(s.ref) c from public.signups s
      where s.verified_at is not null and s.ref <> '' and not public.is_test_dom(s.dom)) t
cross join lateral generate_series(5, greatest(t.c, 4)::int) m(n)
where public.is_milestone(m.n)
on conflict do nothing;

-- Links in the bot's DMs carry s=d (David, 2026-12-05), counted as "Discord DM" on the admin page's Sharing tab.
create or replace function public.log_event(p_kind text, p_ref text, p_src text default '') returns void
language plpgsql security definer set search_path = public as $$
declare v text := case p_src when 't' then 'text' when 'w' then 'whatsapp' when 'h' then 'threads' when 'e' then 'email'
                             when 'n' then 'share' when 'i' then 'instagram' when 'c' then 'copy' when 'd' then 'discord' else '' end;
begin
  if p_kind not in ('open', 'copy', 'text', 'whatsapp', 'threads', 'instagram', 'share') then return; end if;
  if p_ref is null or not exists (select 1 from signups where ref = p_ref) then return; end if;
  perform throttle_check('event', 300, 50000);
  insert into events (kind, ref, src) values (p_kind, p_ref, case when p_kind = 'open' then v else '' end);
end $$;
