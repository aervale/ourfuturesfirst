-- Switching between Organizer and Member, kept in step between Discord and the site.
--
-- * In Discord: someone already in who presses "Join as an organizer" or "Join as a member" in #start-here again is
--   offered "Switch to organizer" / "Switch to member" (discord_status, discord_set_lead) instead of the join form, so
--   nothing is re-posted in #introductions or their campus chat.
-- * Discord -> site: whenever discord_members.lead is set (joining, or switching), their confirmed sign-up's
--   "I'd like to help organize" (spread 'lead') follows. Their name stays as hidden or shown as they chose on the site.
-- * Site -> Discord: ticking or unticking it on the site records the change for their Discord account and pokes the
--   bot (POST .../functions/v1/discord/roles, empty body), which gives or takes the Organizer role. The poke carries
--   nothing, so calling it can only apply what's already waiting here.
-- Each side only acts when the other differs, so the two triggers never bounce back and forth. No backfill.

create table if not exists public.discord_role_changes (
  id bigint generated always as identity primary key,
  discord_id text not null,
  at timestamptz not null default now()
);
alter table public.discord_role_changes enable row level security;

-- Whether this Discord account is in, and as what.
create or replace function public.discord_status(p_discord_id text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('member', true, 'lead', coalesce(lead, false)) from discord_members where discord_id = p_discord_id),
                  '{"member": false}'::jsonb);
$$;

-- "Switch to organizer" / "Switch to member". The sign-up follows through discord_members_lead_to_site.
create or replace function public.discord_set_lead(p_discord_id text, p_lead boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m discord_members;
begin
  update discord_members set lead = p_lead where discord_id = p_discord_id returning * into m;
  if not found then return jsonb_build_object('error', 'not_member'); end if;
  return jsonb_build_object('ok', true, 'lead', p_lead,
    'signed', exists (select 1 from signups s where s.verified_at is not null and (s.id = m.signup_id or s.email = m.email)));
end $$;

-- The bot takes everything waiting, with each person's current choice.
create or replace function public.discord_claim_roles() returns table (discord_id text, lead boolean)
language sql security definer set search_path = public as $$
  with d as (delete from discord_role_changes where id > 0 returning discord_role_changes.discord_id)  -- PostgREST refuses a DELETE without WHERE
  select m.discord_id, coalesce(m.lead, false) from discord_members m where m.discord_id in (select d.discord_id from d);
$$;

revoke all on function public.discord_status(text), public.discord_set_lead(text, boolean), public.discord_claim_roles() from public, anon, authenticated;
grant execute on function public.discord_status(text), public.discord_set_lead(text, boolean), public.discord_claim_roles() to service_role;

-- Discord -> site.
create or replace function public.discord_members_lead_to_site() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.lead is null then return null; end if;
  update signups s set spread = case when new.lead then array_append(array_remove(coalesce(s.spread, '{}'), 'lead'), 'lead')
                                     else array_remove(coalesce(s.spread, '{}'), 'lead') end
  where s.verified_at is not null and (s.id = new.signup_id or s.email = new.email)
    and ('lead' = any(coalesce(s.spread, '{}'))) is distinct from new.lead;
  return null;
exception when others then
  return null;  -- never let the site's copy get in the way of joining or switching
end $$;

drop trigger if exists discord_members_lead_to_site on public.discord_members;
create trigger discord_members_lead_to_site after insert or update of lead on public.discord_members
  for each row execute function public.discord_members_lead_to_site();

-- Site -> Discord.
create or replace function public.poke_discord_roles() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(
    url := 'https://pexnchjiphwyftvhykih.supabase.co/functions/v1/discord/roles',
    headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb);
end $$;

create or replace function public.signups_lead_to_discord() returns trigger
language plpgsql security definer set search_path = public as $$
declare l boolean := 'lead' = any(coalesce(new.spread, '{}')); who text;
begin
  if new.verified_at is null or l = ('lead' = any(coalesce(old.spread, '{}'))) then return null; end if;
  select m.discord_id into who from discord_members m
  where (m.signup_id = new.id or m.email = new.email) and m.lead is distinct from l
  order by (m.signup_id = new.id) desc nulls last limit 1;
  if who is null then return null; end if;
  update discord_members set lead = l where discord_id = who;
  insert into discord_role_changes (discord_id) values (who);
  perform poke_discord_roles();
  return null;
exception when others then
  return null;  -- never let Discord get in the way of saving a sign-up
end $$;

drop trigger if exists signups_lead_to_discord on public.signups;
create trigger signups_lead_to_discord after update of spread on public.signups
  for each row execute function public.signups_lead_to_discord();
