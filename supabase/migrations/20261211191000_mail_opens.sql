-- Counting how many copies of one bulk email were opened, without knowing whose (David, 2026-12-11).
-- An email that wants this carries a tiny invisible image whose address ends in a random code made for that one
-- copy. The code is stored here and nowhere else: it is not kept beside the person it was sent to, so a row says
-- "one copy of this email was opened", never who opened it. Only emails that ask for it carry the image (so far:
-- the reminder to people who have not signed, kind 'sign_reminder'). Code emails and invitations do not.
-- The number is rough: many university inboxes hide images until asked, and some mail systems load them unasked.
-- Applying this file sends nothing.

create table if not exists public.mail_opens (
  token uuid primary key,
  kind text not null,
  made_at timestamptz not null default now(),
  first_at timestamptz,
  last_at timestamptz,
  n integer not null default 0);
alter table public.mail_opens enable row level security;
revoke all on table public.mail_opens from public, anon, authenticated;

-- The image was asked for (Edge Function mail-open). A code we never made changes nothing.
create or replace function public.mail_open(p_token uuid) returns void
language sql security definer set search_path = public as $$
  update mail_opens set n = n + 1, first_at = coalesce(first_at, now()), last_at = now() where token = p_token $$;
revoke execute on function public.mail_open(uuid) from public, anon, authenticated;
grant execute on function public.mail_open(uuid) to service_role;

-- Read it back:
--   select kind, count(*) copies, count(first_at) opened,
--          count(*) filter (where last_at > made_at + interval '2 minutes') opened_after_2_min  -- scanners load it within seconds
--   from public.mail_opens group by kind;
