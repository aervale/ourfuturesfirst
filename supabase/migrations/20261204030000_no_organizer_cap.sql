-- No limit on campus organizers per university (David, 2026-12-04). Anyone can become an organizer unless an admin
-- has switched their university off (organizer_closed), which stays. The organizer_caps table and its admin
-- functions are left in place but nothing reads them any more.

create or replace function public.signups_organizer_cap() returns trigger
language plpgsql security definer set search_path = public as $$
declare already boolean;
begin
  if not ('lead' = any(new.spread)) then return new; end if;
  if tg_op = 'UPDATE' then already := 'lead' = any(old.spread);
  else already := exists (select 1 from signups where email = new.email and 'lead' = any(spread)); end if;
  if already then return new; end if;
  if exists (select 1 from organizer_closed where dom = new.dom) then
    new.spread := array_remove(new.spread, 'lead');
  end if;
  return new;
end $$;

create or replace function public.organizer_room(p_dom text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('count', (select count(*) from signups where dom = p_dom and 'lead' = any(spread)),
    'closed', exists (select 1 from organizer_closed where dom = p_dom));
$$;
