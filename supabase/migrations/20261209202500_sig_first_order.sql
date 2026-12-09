-- "First signature from X! We've now reached N universities.": N is now that university's own place among first
-- signatures (by when it was crossed), not the count at the moment of posting. Several first signatures taken in
-- one go used to all show the same N (six posts said 6 on release day; edited by hand to 1-6). Rows also come out
-- oldest first, so posts with the same threshold go out in order.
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
      (select count(*)::int from sig_milestones z where z.n = 1 and (z.crossed_at, z.dom) <= (m.crossed_at, m.dom)) unis,
      null::text span, m.crossed_at),
  r as (
    update sig_recaps r set posted_at = now() where r.posted_at is null
    returning 'sigrecap'::text kind, null::text dom, null::text uni, r.n, null::text channel_id, null::jsonb top, r.unis, r.span, r.slot crossed_at)
  select t.kind, t.dom, t.uni, t.n, t.channel_id, t.top, t.unis, t.span
  from (select * from m union all select * from r) t order by t.crossed_at, t.dom;
$$;
revoke all on function public.claim_sig_updates() from public, anon, authenticated;
grant execute on function public.claim_sig_updates() to service_role;
