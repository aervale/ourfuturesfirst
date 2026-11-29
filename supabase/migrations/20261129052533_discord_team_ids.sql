-- The Discord accounts of the core team: members whose confirmed email is on the core team list (discord_team).
-- The bot adds them to each new ticket thread (a private thread in #tickets). Only the bot calls it, with the service key.
create or replace function public.discord_team_ids() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(m.discord_id), '{}') from discord_members m join discord_team t on t.email = m.email;
$$;
revoke execute on function public.discord_team_ids() from public, anon, authenticated;
