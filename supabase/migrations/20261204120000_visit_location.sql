-- Visits get an approximate place, for the map on the admin page's Analytics tab (David, 2026-12-04).
--
-- Cloudflare, which serves the site, works out from the IP address roughly where a visitor is: city, state and a
-- point near the city's middle. The page asks our own server for it (/geo, in functions/_middleware.js) and passes it
-- to log_visit. The point is rounded to one decimal place (about 10 km), so it marks a town, never an address.
-- Visits from before this have no place.

alter table public.visits add column if not exists region text not null default '';
alter table public.visits add column if not exists city text not null default '';
alter table public.visits add column if not exists lat real;
alter table public.visits add column if not exists lon real;

drop function if exists public.log_visit(text, text, text, text, text, text, boolean);
create or replace function public.log_visit(p_tz text default '', p_device text default '', p_referrer text default '',
  p_ref text default '', p_link text default '', p_src text default '', p_signed boolean default false,
  p_region text default '', p_city text default '', p_lat real default null, p_lon real default null) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare
  hd jsonb := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  xff text[] := string_to_array(replace(coalesce(hd->>'x-forwarded-for', ''), ' ', ''), ',');
  ip text := coalesce(nullif(hd->>'cf-connecting-ip', ''), nullif(hd->>'sb-forwarded-for', ''), xff[array_length(xff, 1)], '');
  hh bytea;
  ref_host text;
  ok_point boolean := p_lat between -90 and 90 and p_lon between -180 and 180;
begin
  perform throttle_check('visit', 300, 50000);
  if ip = '' then return; end if;
  hh := hmac(convert_to(ip, 'UTF8'), (select k from visit_salt limit 1), 'sha256');
  if exists (select 1 from visits where h = hh and at > now() - interval '30 minutes') then return; end if;
  -- only the host of the referring site, and never our own
  ref_host := lower(substring(coalesce(p_referrer, '') from '^https?://(?:www\.)?([^/:?#]+)'));
  if ref_host is null or ref_host = 'ourfuturesfirst.org' then ref_host := ''; end if;
  insert into visits (h, country, tz, device, referrer, ref, link, src, signed, region, city, lat, lon) values (
    hh,
    upper(left(coalesce(nullif(hd->>'cf-ipcountry', ''), ''), 2)),
    left(coalesce(p_tz, ''), 60),
    case when p_device in ('phone', 'tablet', 'computer') then p_device else '' end,
    left(ref_host, 80),
    case when p_ref ~ '^[a-z0-9]{8}$' then p_ref else '' end,
    case when p_link ~ '^[a-z0-9-]{3,40}$' then p_link else '' end,
    case when p_src ~ '^[a-z]$' then p_src else '' end,
    coalesce(p_signed, false),
    left(regexp_replace(coalesce(p_region, ''), '[<>]', '', 'g'), 60),
    left(regexp_replace(coalesce(p_city, ''), '[<>]', '', 'g'), 60),
    case when ok_point then round(p_lat::numeric, 1)::real end,
    case when ok_point then round(p_lon::numeric, 1)::real end);
end $$;
revoke execute on function public.log_visit(text, text, text, text, text, text, boolean, text, text, real, real) from public;
grant execute on function public.log_visit(text, text, text, text, text, text, boolean, text, text, real, real) to anon, authenticated;

-- For the admin page: as before, with the place added at the end:
-- [..., had a sign-up, state or region, city, latitude, longitude]
create or replace function public.admin_visits() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return jsonb_build_object(
    'since', (select min(at) from visits),
    'visits', coalesce((select jsonb_agg(jsonb_build_array(extract(epoch from v.at)::bigint, encode(substring(v.h from 1 for 4), 'hex'),
        v.country, v.tz, v.device, v.referrer, v.ref, v.link, v.src, v.signed, v.region, v.city, v.lat, v.lon) order by v.at)
      from (select * from visits where at > now() - interval '90 days' order by at desc limit 50000) v), '[]'::jsonb));
end $$;
