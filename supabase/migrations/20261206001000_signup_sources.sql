-- Where each sign-up came from (David, 2026-12-06), for the admin page's Sources table on the Sharing tab.
--
-- The public page remembers the first way a browser arrived (localStorage off_src: the s= tag, personal link ?r=,
-- named link ?l=, the referring site's host, and when) and sends it once, right after the sign-up, with the sign-up's
-- edit token, the same way claim_link does. If the browser has nothing (another browser, cleared storage), the
-- network's earliest visit from the last 30 days that carried a source is used instead, matched by the same salted
-- hash log_visit keeps (never the address itself). `signups` itself is not changed.

create table if not exists public.signup_sources (
  signup_id uuid primary key references public.signups(id) on delete cascade,
  src       text not null default '',   -- the s= tag letter: c t w h i n e d
  ref       text not null default '',   -- personal link (?r=) it arrived through
  link      text not null default '',   -- named link (?l=) it arrived through
  referrer  text not null default '',   -- referring site, host only, never our own
  first_at  timestamptz,                -- when that first arrival was
  matched   boolean not null default false, -- true when found from the network's visits, not the browser
  at        timestamptz not null default now()
);
alter table public.signup_sources enable row level security;
revoke all on table public.signup_sources from anon, authenticated;

create or replace function public.save_source(p_token uuid, p_src text default '', p_ref text default '', p_link text default '',
  p_referrer text default '', p_first bigint default null) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare
  sid uuid;
  s text := case when p_src ~ '^[a-z]$' then p_src else '' end;
  r text := case when p_ref ~ '^[a-z0-9]{8}$' then p_ref else '' end;
  l text := case when p_link ~ '^[a-z0-9-]{3,40}$' then p_link else '' end;
  host text := lower(substring(coalesce(p_referrer, '') from '^(?:https?://)?(?:www\.)?([a-z0-9.-]+)'));
  f timestamptz := case when p_first between extract(epoch from now() - interval '120 days') and extract(epoch from now()) + 300
                        then to_timestamp(p_first) end;
  m boolean := false;
  hd jsonb; xff text[]; ip text; v visits;
begin
  -- only a sign-up made in the last day, so an old token can't rewrite where someone came from
  select id into sid from signups where edit_token = p_token and created_at > now() - interval '1 day';
  if sid is null or exists (select 1 from signup_sources where signup_id = sid) then return; end if;
  perform throttle_check('source', 300, 50000);
  if host is null or host = 'ourfuturesfirst.org' then host := ''; end if;
  host := left(host, 80);
  if s = '' and r = '' and l = '' and host = '' then
    hd := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
    xff := string_to_array(replace(coalesce(hd->>'x-forwarded-for', ''), ' ', ''), ',');
    ip := coalesce(nullif(hd->>'cf-connecting-ip', ''), nullif(hd->>'sb-forwarded-for', ''), xff[array_length(xff, 1)], '');
    if ip <> '' then
      select * into v from visits
       where visits.h = hmac(convert_to(ip, 'UTF8'), (select k from visit_salt limit 1), 'sha256')
         and at > now() - interval '30 days' and not signed
         and (visits.src <> '' or visits.ref <> '' or visits.link <> '' or visits.referrer <> '')
       order by at limit 1;
      if found then s := v.src; r := v.ref; l := v.link; host := v.referrer; f := v.at; m := true; end if;
    end if;
  end if;
  insert into signup_sources (signup_id, src, ref, link, referrer, first_at, matched)
  values (sid, s, r, l, host, f, m) on conflict (signup_id) do nothing;
end $$;
revoke execute on function public.save_source(uuid, text, text, text, text, bigint) from public;
grant execute on function public.save_source(uuid, text, text, text, text, bigint) to anon, authenticated;

-- For the admin page: one entry per sign-up,
-- [sign-up id, s= tag or channel word, personal link, named link, referring site, first arrival (seconds), how known]
-- how known: 'page' (the browser said), 'visit' (matched from the network's visits), and for sign-ups from before
-- this change: 'link' (credited to a named link), 'open' (a guess: the latest tagged open of the link they joined
-- through, in the 6 hours before), 'invite' (their address had been sent an invitation first), 'ref' (joined
-- through someone's link, channel not known), '' (nothing known).
create or replace function public.admin_sources() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return coalesce((select jsonb_agg(x.a) from (
    select jsonb_build_array(s.id, coalesce(ss.src, op.src, case when inv.y then 'e' end, ''), coalesce(ss.ref, s.ref_by, ''),
      coalesce(nullif(ss.link, ''), ls.slug, ''), coalesce(ss.referrer, ''), extract(epoch from ss.first_at)::bigint,
      case when ss.signup_id is not null then case when ss.matched then 'visit' else 'page' end
           when ls.slug is not null then 'link' when op.src is not null then 'open' when inv.y then 'invite'
           when coalesce(s.ref_by, '') <> '' then 'ref' else '' end) a
    from signups s
    left join signup_sources ss on ss.signup_id = s.id
    left join link_signups ls on ls.signup_id = s.id
    left join lateral (select true y where exists (select 1 from invites i where i.email = s.email and i.sent_at is not null and i.sent_at < s.created_at)) inv on true
    left join lateral (select e.src from events e where coalesce(s.ref_by, '') <> '' and e.kind = 'open' and e.ref = s.ref_by and e.src <> ''
                         and e.at between s.created_at - interval '6 hours' and s.created_at order by e.at desc limit 1) op on true) x), '[]'::jsonb);
end $$;
revoke execute on function public.admin_sources() from public, anon;
grant execute on function public.admin_sources() to authenticated;
