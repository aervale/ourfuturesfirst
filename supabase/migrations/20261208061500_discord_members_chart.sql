-- Discord members over time, for the admin page (David, 2026-12-08).
--
-- Discord tells us when each person joined the server only in its member list, and the bot gets no "someone joined"
-- event, so the `discord-members-sync` function reads that list every hour and stores it here. Someone who leaves
-- stays (left_at), so the "joined" line never drops. `discord_marks` holds the moments worth marking on the chart:
-- the ones before this change are listed below, and the sync adds any later ping in #announcements or #start-here.
-- Reminder DMs are read from discord_nudges, not stored here.

create table public.discord_server_members (
  discord_id text primary key,
  joined_at  timestamptz not null,
  seen_at    timestamptz not null default now(),
  left_at    timestamptz
);
alter table public.discord_server_members enable row level security;

create table public.discord_marks (
  id    bigint generated always as identity primary key,
  at    timestamptz not null,
  until timestamptz,
  reach boolean not null default false,   -- true: it reached people who had not verified yet
  note  text not null,
  key   text unique                        -- the Discord message, for marks the sync adds
);
alter table public.discord_marks enable row level security;

insert into public.discord_marks (at, until, reach, note) values
  ('2026-12-03 17:00+00', null, false, 'Sign-ups open to everyone.'),
  ('2026-12-05 16:17+00', null, false, '@everyone in #announcements (only verified people could see the channel then).'),
  ('2026-12-05 20:37+00', null, false, 'Bot starts sending the welcome DM with your personal link.'),
  ('2026-12-06 01:01+00', null, false, 'Milestone posts start: kickoff posts in 14 campus channels and 38 DMs.'),
  ('2026-12-06 06:47+00', '2026-12-06 07:15+00', false, '#announcements opened to unverified people; "Skip the intro for now" button added.'),
  ('2026-12-06 22:50+00', null, true,  '@everyone in #announcements, now visible to unverified people.'),
  ('2026-12-07 01:30+00', '2026-12-07 02:01+00', false, 'Role pings in every campus channel (verified people only).');

-- Called by the discord-members-sync function with the whole member list and the pings it found.
create function public.discord_sync_members(p_members jsonb, p_pings jsonb) returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if jsonb_typeof(p_members) <> 'array' or jsonb_array_length(p_members) = 0 then return 0; end if;
  insert into discord_server_members (discord_id, joined_at)
    select m->>'id', (m->>'joined')::timestamptz from jsonb_array_elements(p_members) m where m->>'id' is not null and m->>'joined' is not null
  on conflict (discord_id) do update set seen_at = now(), left_at = null,
    joined_at = least(discord_server_members.joined_at, excluded.joined_at);
  get diagnostics n = row_count;
  update discord_server_members s set left_at = now() where s.left_at is null
    and not exists (select 1 from jsonb_array_elements(p_members) m where m->>'id' = s.discord_id);
  -- pings from before this went live are already listed above
  insert into discord_marks (at, reach, note, key)
    select (p->>'at')::timestamptz, coalesce((p->>'reach')::boolean, false), left(p->>'note', 200), p->>'key'
    from jsonb_array_elements(coalesce(p_pings, '[]'::jsonb)) p
    where p->>'key' is not null and (p->>'at')::timestamptz > '2026-12-08 06:00+00'
  on conflict (key) do nothing;
  return n;
end $$;
revoke execute on function public.discord_sync_members(jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.discord_sync_members(jsonb, jsonb) to service_role;

create function public.poke_discord_members() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(
    url := 'https://pexnchjiphwyftvhykih.supabase.co/functions/v1/discord-members-sync',
    headers := '{"Content-Type": "application/json"}'::jsonb, body := '{}'::jsonb, timeout_milliseconds := 60000);
end $$;
revoke execute on function public.poke_discord_members() from public, anon, authenticated;
select cron.schedule('discord-members-sync', '50 * * * *', 'select public.poke_discord_members()');

-- What the admin chart draws. people: [joined the server, verified, introduction posted] as seconds (null = not yet).
create function public.admin_discord_chart() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return jsonb_build_object(
    'people', coalesce((select jsonb_agg(jsonb_build_array(
        extract(epoch from least(s.joined_at, m.joined_at))::bigint,
        extract(epoch from m.joined_at)::bigint,
        case when coalesce(m.intro, '') <> '' then extract(epoch from greatest(m.joined_at,
          case when m.intro_msg ~ '^\d{17,20}$' then to_timestamp(((m.intro_msg::bigint >> 22) + 1420070400000) / 1000.0) end))::bigint end))
      from discord_server_members s full join discord_members m using (discord_id)), '[]'::jsonb),
    'marks', coalesce((select jsonb_agg(jsonb_build_object('at', extract(epoch from x.at)::bigint, 'until', extract(epoch from x.until)::bigint, 'reach', x.reach, 'note', x.note) order by x.at)
      from (select at, until, reach, note from discord_marks
            union all
            -- reminder DMs to people waiting in #start-here: one mark per day they went out in bulk
            select min(h.first), nullif(max(h.last), min(h.first)), true,
                   'Reminder DMs to ' || sum(h.n) || ' people waiting in #start-here' || case when sum(h.n2) > 0 then ' (' || sum(h.n2) || ' of them a last reminder).' else '.' end
            from (select date_trunc('hour', sent_at) hr, min(sent_at) first, max(sent_at) last, count(*) n, count(*) filter (where round = 2) n2
                  from discord_nudges where ok group by 1 having count(*) >= 10) h
            group by (h.hr at time zone 'America/New_York')::date) x), '[]'::jsonb),
    'synced', (select extract(epoch from max(seen_at))::bigint from discord_server_members));
end $$;
revoke execute on function public.admin_discord_chart() from public, anon, authenticated;
grant execute on function public.admin_discord_chart() to authenticated;
