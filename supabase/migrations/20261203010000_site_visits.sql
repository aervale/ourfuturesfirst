-- Site visits, for the admin page (David, 2026-12-03).
--
-- The public page calls log_visit() once when it opens. The visitor's IP address is read here, from the request
-- headers, and is never stored: only an HMAC of it with a random salt that lives in the database (visit_salt, made
-- below, never in this repository). The same address always gives the same hash, so repeat visits and people
-- sharing one network can be counted, but the hash can't be turned back into the address.
--
-- Also kept: when, the country Cloudflare reports (if it passes one on), the browser's time zone, phone/tablet/
-- computer, the site that sent them (host only), which personal or tracked link they came through, and whether
-- this browser already has a sign-up. A second visit from the same address within 30 minutes isn't counted again.
-- Admins' own browsers don't call it (the page's off_notrack flag).

create table if not exists public.visit_salt (k bytea not null);
alter table public.visit_salt enable row level security;
revoke all on table public.visit_salt from anon, authenticated;
insert into public.visit_salt (k) select extensions.gen_random_bytes(32) where not exists (select 1 from public.visit_salt);

create table if not exists public.visits (
  id bigserial primary key,
  at timestamptz not null default now(),
  h bytea not null,
  country text not null default '',
  tz text not null default '',
  device text not null default '',
  referrer text not null default '',
  ref text not null default '',
  link text not null default '',
  src text not null default '',
  signed boolean not null default false
);
create index if not exists visits_h_at on public.visits (h, at);
create index if not exists visits_at on public.visits (at);
alter table public.visits enable row level security;
revoke all on table public.visits from anon, authenticated;

create or replace function public.log_visit(p_tz text default '', p_device text default '', p_referrer text default '',
  p_ref text default '', p_link text default '', p_src text default '', p_signed boolean default false) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare
  hd jsonb := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  xff text[] := string_to_array(replace(coalesce(hd->>'x-forwarded-for', ''), ' ', ''), ',');
  ip text := coalesce(nullif(hd->>'cf-connecting-ip', ''), nullif(hd->>'sb-forwarded-for', ''), xff[array_length(xff, 1)], '');
  hh bytea;
  ref_host text;
begin
  perform throttle_check('visit', 300, 50000);
  if ip = '' then return; end if;
  hh := hmac(convert_to(ip, 'UTF8'), (select k from visit_salt limit 1), 'sha256');
  if exists (select 1 from visits where h = hh and at > now() - interval '30 minutes') then return; end if;
  -- only the host of the referring site, and never our own
  ref_host := lower(substring(coalesce(p_referrer, '') from '^https?://(?:www\.)?([^/:?#]+)'));
  if ref_host is null or ref_host = 'ourfuturesfirst.org' then ref_host := ''; end if;
  insert into visits (h, country, tz, device, referrer, ref, link, src, signed) values (
    hh,
    upper(left(coalesce(nullif(hd->>'cf-ipcountry', ''), ''), 2)),
    left(coalesce(p_tz, ''), 60),
    case when p_device in ('phone', 'tablet', 'computer') then p_device else '' end,
    left(ref_host, 80),
    case when p_ref ~ '^[a-z0-9]{8}$' then p_ref else '' end,
    case when p_link ~ '^[a-z0-9-]{3,40}$' then p_link else '' end,
    case when p_src ~ '^[a-z]$' then p_src else '' end,
    coalesce(p_signed, false));
end $$;
revoke execute on function public.log_visit(text, text, text, text, text, text, boolean) from public;
grant execute on function public.log_visit(text, text, text, text, text, text, boolean) to anon, authenticated;

-- For the admin page: the last 90 days of visits as
-- [seconds, visitor (first 4 bytes of the hash, as hex), country, time zone, device, referring site, personal link, tracked link, channel, had a sign-up]
create or replace function public.admin_visits() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return jsonb_build_object(
    'since', (select min(at) from visits),
    'visits', coalesce((select jsonb_agg(jsonb_build_array(extract(epoch from v.at)::bigint, encode(substring(v.h from 1 for 4), 'hex'),
        v.country, v.tz, v.device, v.referrer, v.ref, v.link, v.src, v.signed) order by v.at)
      from (select * from visits where at > now() - interval '90 days' order by at desc limit 50000) v), '[]'::jsonb));
end $$;
revoke execute on function public.admin_visits() from public, anon;
grant execute on function public.admin_visits() to authenticated;
