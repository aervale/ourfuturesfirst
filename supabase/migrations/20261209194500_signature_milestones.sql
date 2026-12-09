-- From the letter's release on, the bot's Discord updates count signatures and go in #signatures (David, 2026-12-09).
-- The old #updates channel was renamed #interest and moved to an Archive category.
-- Apply AFTER migration launch (needs public.signatures and launched()). Until the "launch" switch is on, everything
-- here behaves as before.
--
--  * a university's first signature, and a university crossing 5, 10, 20, 50, 100, ... signatures (also in its
--    campus channel with its top 3 sharers, pinging its role): rows in sig_milestones, made by a trigger on signatures.
--    Signatures start from zero, so every university gets its "first signature" post again.
--  * recaps on release day at 3:30, 4, 5, 6, 8, 10 PM and 12 AM Eastern, counted since the 3 PM release ("in the past
--    30 minutes", "past hour", "past 2 hours", ...), then at 12 PM, 6 PM and 12 AM as before; counted since the
--    release until it is 24 hours old, then over the last 24 hours. Rows in sig_recaps.
--  * sign-up milestones (uni_milestones, recaps) stop once launched; link milestone DMs go on as before.
-- The discord-milestones function takes these with claim_sig_updates().

create table if not exists public.sig_milestones (
  dom text not null,
  n int not null,
  uni text not null,
  crossed_at timestamptz not null default now(),
  posted_at timestamptz,
  primary key (dom, n)
);
alter table public.sig_milestones enable row level security;

create table if not exists public.sig_recaps (
  slot timestamptz primary key,   -- the minute it's for
  n int not null,
  unis int not null default 0,    -- since the release: universities with a signature; later: new ones in 24 hours
  span text not null,             -- 'past 30 minutes', 'past hour', 'past 2 hours', ..., 'last 24 hours'
  posted_at timestamptz
);
alter table public.sig_recaps enable row level security;
revoke all on table public.sig_milestones, public.sig_recaps from public, anon, authenticated;

create or replace function public.signatures_milestone()
returns trigger language plpgsql security definer set search_path = public as $$
declare s signups; n bigint;
begin
  select * into s from signups where id = new.signup_id;
  if not found or s.verified_at is null or is_test_dom(s.dom) then return null; end if;
  -- one university at a time, so two people signing in the same instant can't both miss a threshold
  perform pg_advisory_xact_lock(hashtext('sig:' || s.dom));
  select count(*) into n from signatures g join signups x on x.id = g.signup_id where x.dom = s.dom and x.verified_at is not null;
  if n = 1 or is_milestone(n) then
    insert into sig_milestones (dom, n, uni) values (s.dom, n, s.uni) on conflict do nothing;
    if found then perform poke_discord_updates(); end if;
  end if;
  return null;
exception when others then
  return null;  -- never let a Discord post get in the way of signing
end $$;

drop trigger if exists signatures_milestone on public.signatures;
create trigger signatures_milestone after insert on public.signatures
  for each row execute function public.signatures_milestone();

-- As in uni_milestones, but once launched a confirmed sign-up no longer makes a sign-up milestone (it is signed at
-- the same moment, and the signature makes its own). Link milestone DMs are unchanged.
create or replace function public.signups_milestone()
returns trigger language plpgsql security definer set search_path = public as $$
declare n bigint; up record; poke boolean := false;
begin
  if new.verified_at is null or (tg_op = 'UPDATE' and old.verified_at is not null) or is_test_dom(new.dom) then
    return null;
  end if;
  if not launched() then
    select count(*) into n from signups where dom = new.dom and verified_at is not null;
    if n = 1 or is_milestone(n) then
      insert into uni_milestones (dom, n, uni) values (new.dom, n, new.uni) on conflict do nothing;
      poke := poke or found;
    end if;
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

-- Run every half hour by pg_cron; New York time is checked here (so daylight saving is handled).
create or replace function public.queue_recap()
returns void language plpgsql security definer set search_path = public as $$
declare
  launch_at constant timestamptz := '2026-12-09 15:00 America/New_York';
  h int := extract(hour from now() at time zone 'America/New_York');
  m int := extract(minute from now() at time zone 'America/New_York');
  mins int := round(extract(epoch from now() - launch_at) / 60);
  since timestamptz; span text; n int; u int;
begin
  if not launched() then
    -- before the release: sign-ups in the last 24 hours, at 12 AM, 12 PM and 6 PM
    if m <> 0 or h not in (0, 12, 18) then return; end if;
    select count(*) into n from signups
    where verified_at > now() - interval '24 hours' and not is_test_dom(dom);
    if n = 0 then return; end if;
    select count(*) into u from (select dom from signups where verified_at is not null and not is_test_dom(dom)
      group by dom having min(verified_at) > now() - interval '24 hours') t;
    insert into recaps (slot, n, new_unis) values (date_trunc('hour', now()), n, u) on conflict do nothing;
    if found then perform poke_discord_updates(); end if;
    return;
  end if;
  if mins <= 9 * 60 + 15 then   -- release day, up to 12 AM
    if not ((h = 15 and m = 30) or (m = 0 and h in (16, 17, 18, 20, 22, 0))) then return; end if;
  elsif m <> 0 or h not in (0, 12, 18) then return;
  end if;
  if mins < 24 * 60 - 15 then
    since := launch_at;
    span := case when mins < 45 then 'past 30 minutes' when mins < 90 then 'past hour' else 'past ' || round(mins / 60.0) || ' hours' end;
    select count(*), count(distinct x.dom) into n, u from signatures g join signups x on x.id = g.signup_id
    where x.verified_at is not null and not is_test_dom(x.dom);
  else
    since := now() - interval '24 hours';
    span := 'last 24 hours';
    select count(*) into n from signatures g join signups x on x.id = g.signup_id
    where g.signed_at > since and x.verified_at is not null and not is_test_dom(x.dom);
    select count(*) into u from (select x.dom from signatures g join signups x on x.id = g.signup_id
      where x.verified_at is not null and not is_test_dom(x.dom) group by x.dom having min(g.signed_at) > since) t;
  end if;
  if n = 0 then return; end if;
  insert into sig_recaps (slot, n, unis, span) values (date_trunc('minute', now()), n, u, span) on conflict do nothing;
  if found then perform poke_discord_updates(); end if;
end $$;

-- Everything about signatures waiting to be posted, marked as posted in the same step.
create or replace function public.claim_sig_updates()
returns table (kind text, dom text, uni text, n int, channel_id text, top jsonb, unis int, span text)
language sql security definer set search_path = public as $$
  with m as (
    update sig_milestones m set posted_at = now()
    where m.posted_at is null
    returning 'sig'::text kind, m.dom,
      coalesce((select d.uni from discord_unis d where d.dom = m.dom), m.uni) uni,
      m.n, (select d.channel_id from discord_unis d where d.dom = m.dom) channel_id,
      uni_top_sharers(m.dom) top,
      (select count(distinct x.dom)::int from signatures g join signups x on x.id = g.signup_id
        where x.verified_at is not null and not is_test_dom(x.dom)) unis,
      null::text span),
  r as (
    update sig_recaps r set posted_at = now() where r.posted_at is null
    returning 'sigrecap'::text kind, null::text dom, null::text uni, r.n, null::text channel_id, null::jsonb top, r.unis, r.span)
  select * from m union all select * from r;
$$;
revoke all on function public.claim_sig_updates() from public, anon, authenticated;
grant execute on function public.claim_sig_updates() to service_role;
revoke all on function public.signatures_milestone() from public, anon, authenticated;
revoke all on function public.queue_recap() from public, anon, authenticated;

select cron.schedule('discord-recap', '0,30 * * * *', 'select public.queue_recap()');

-- Applied a few minutes after the release: the thresholds already crossed by then are queued once, so those
-- universities get their posts too (nothing to do on a database with no signatures).
insert into public.sig_milestones (dom, n, uni)
select t.dom, k.n, t.uni
from (select x.dom, min(x.uni) uni, count(*) c from public.signatures g join public.signups x on x.id = g.signup_id
      where x.verified_at is not null and not public.is_test_dom(x.dom) group by x.dom) t
join lateral (select n::int from generate_series(1, t.c) n where n = 1 or public.is_milestone(n)) k on true
on conflict do nothing;
select public.poke_discord_updates() where exists (select 1 from public.sig_milestones where posted_at is null);
