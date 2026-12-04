-- Discord: people can edit their own introduction (David, 2026-12-03).
--
-- The bot now puts an "Edit my intro" button under the intros it posts in #introductions and in the campus channel,
-- and remembers which two messages those were. Pressing it opens the intro form filled in with what's there now;
-- only the person the intro belongs to can use it. Saving rewrites both messages and posts the old and new text in
-- #mod-log, since intros aren't checked by anyone before they go up. The same length rules as joining apply.
-- Intros posted before this have no button and stay as they are.

alter table public.discord_members add column if not exists intro_msg text;
alter table public.discord_members add column if not exists campus_msg text;

-- The two messages the bot just posted for this person.
create or replace function public.discord_intro_posted(p_discord_id text, p_intro_msg text, p_campus_msg text) returns void
language sql security definer set search_path = public as $$
  update discord_members set intro_msg = nullif(p_intro_msg, ''), campus_msg = nullif(p_campus_msg, '') where discord_id = p_discord_id;
$$;

-- What the edit form opens with.
create or replace function public.discord_intro(p_discord_id text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('intro', intro, 'lead', coalesce(lead, false)) from discord_members where discord_id = p_discord_id), '{}'::jsonb);
$$;

-- Save an edited intro. Returns the old one, and where to rewrite it.
create or replace function public.discord_set_intro(p_discord_id text, p_intro text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m discord_members; i text := left(trim(coalesce(p_intro, '')), 1000); old text;
begin
  select * into m from discord_members where discord_id = p_discord_id;
  if not found then return jsonb_build_object('error', 'not_member'); end if;
  if char_length(i) < 20 then return jsonb_build_object('error', 'short_intro'); end if;
  if char_length(i) < 100 and coalesce(m.lead, false) then return jsonb_build_object('error', 'short_organizer_intro'); end if;
  old := m.intro;
  update discord_members set intro = i where discord_id = p_discord_id;
  return jsonb_build_object('intro', i, 'old', old, 'uni', m.uni, 'dom', m.dom, 'intro_msg', m.intro_msg, 'campus_msg', m.campus_msg);
end $$;

revoke execute on function public.discord_intro_posted(text, text, text), public.discord_intro(text), public.discord_set_intro(text, text)
  from public, anon, authenticated;
grant execute on function public.discord_intro_posted(text, text, text), public.discord_intro(text), public.discord_set_intro(text, text)
  to service_role;
