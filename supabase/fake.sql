-- Extra made-up data for trying the admin page locally, on top of supabase/seed.sql: Discord members and
-- requests, invitations, email delivery events, removed sign-ups, opt-outs and a closed university.
-- Local only. It is kept out of seed.sql because discord/test.mjs needs the Discord tables empty.
--   docker exec -i supabase_db_uni_open_letter psql -U postgres -q < supabase/fake.sql
-- Safe to run again: it clears what it adds first. Every address is made up (the seed's own sign-ups or example.edu).
begin;
delete from discord_members; delete from discord_requests; delete from invites; delete from mail_events;
delete from removals; delete from email_optout; delete from organizer_closed; delete from discord_team;

-- 60 confirmed sign-ups have linked Discord, organizers first; each wrote an introduction
with intros(k, txt) as (values
  (0, 'Second-year studying CS and philosophy. I want our campus to have a real say in how frontier AI gets built, and I am happy to table at the student center.'),
  (1, 'Grad student in public policy. I have organized two petitions before and can help with outreach to department mailing lists.'),
  (2, 'Undergrad in math. Mostly here to read the drafts and bring a few friends from the robotics club.'),
  (3, 'I run a reading group on AI governance and would love to turn it into a signing drive this spring.'),
  (4, 'Biology major, worried about how fast this is moving. Can help with flyers and the dining hall table.'),
  (5, 'Postdoc in ML. Happy to answer technical questions from students who are unsure what the letter is asking for.')),
picked as (
  select s.*, row_number() over (order by ('lead' = any(s.spread)) desc, s.verified_at) n
  from signups s where s.verified_at is not null)
insert into discord_members (discord_id, discord_name, email, dom, uni, signup_id, joined_at, intro)
select (1000000000000000 + n * 7919)::text, lower(split_part(coalesce(nullif(name, ''), 'student'), ' ', 1)) || n,
  email, dom, uni, id, now() - (n * interval '71 minutes'), (select txt from intros where k = n % 6)
from picked where n <= 60;

-- Discord "Didn't get a code?" requests: three waiting, one approved, one declined
insert into discord_requests (discord_id, discord_name, email, dom, uni, message_id, asked_at, decided_at, decided_by, approved, intro) values
  ('2000000000000001', 'maya.r', 'mrivera@example.edu', 'mit.edu', 'MIT', null, now() - interval '25 minutes', null, null, null, 'Junior in EECS, my code never arrived. I want to help at MIT.'),
  ('2000000000000002', 'jonah_k', 'jkim@example.edu', 'stanford.edu', 'Stanford', null, now() - interval '3 hours', null, null, null, 'Signed last week, would like to join the Stanford channel.'),
  ('2000000000000003', 'priya', 'psharma@example.edu', 'umich.edu', 'University of Michigan', null, now() - interval '9 hours', null, null, null, 'Organizer for the AI safety club here; Outlook ate the email.'),
  ('2000000000000004', 'leo', 'lchen@example.edu', 'berkeley.edu', 'UC Berkeley', null, now() - interval '1 day', now() - interval '20 hours', 'Local test mode', true, 'Grad student, happy to help with Berkeley.'),
  ('2000000000000005', 'anon123', 'anon@example.edu', 'yale.edu', 'Yale', null, now() - interval '2 days', now() - interval '47 hours', 'Local test mode', false, 'hi');

-- Invitations: 25 confirmed people each invited a few friends; most were sent, some named
insert into invites (signup_id, email, created_at, sent_at, named)
select s.id, 'friend' || s.n || '_' || g || '@' || s.dom, now() - (s.n * interval '3 hours'), now() - (s.n * interval '3 hours') + interval '4 seconds', s.n % 3 <> 0
from (select id, dom, row_number() over (order by verified_at) n from signups where verified_at is not null limit 25) s,
     generate_series(1, 1 + (s.n % 4)) g;

-- Email delivery: 140 emails over the past week. Most delivered in seconds; a few delayed, two bounced, one marked as spam
with m as (
  select g, now() - (g * interval '71 minutes') sent, s.email,
         case when g % 5 = 0 then 'Alex invited you to help write an open letter on AI' when g % 11 = 0 then '482913 is your Our Futures First Discord code' else 'Confirm your sign-up' end subj,
         round((0.3 + (g % 7) * 0.35)::numeric, 1) q
  from generate_series(1, 140) g
  join lateral (select email from signups order by created_at offset (g * 7) % 1300 limit 1) s on true)
insert into mail_events (svix_id, email_id, type, at, sent_at, recipient, subject, detail, queued_s)
select 'msg_' || g || '_' || t, 'email-' || g, t,
  case t when 'sent' then sent when 'delivery_delayed' then sent + interval '2 minutes' when 'delivered' then sent + case when g % 23 = 0 then interval '14 minutes' else (1 + g % 6) * interval '1 second' end
         else sent + interval '3 seconds' end,
  sent, email, subj,
  case t when 'bounced' then 'Mailbox does not exist' when 'delivery_delayed' then 'Receiving server asked us to try again later' else '' end,
  case when t = 'sent' then q end
from m, unnest(case when g in (37, 88) then array['sent', 'bounced']
                    when g = 64 then array['sent', 'delivered', 'complained']
                    when g % 23 = 0 then array['sent', 'delivery_delayed', 'delivered']
                    else array['sent', 'delivered'] end) t;

-- Removed sign-ups
insert into removals (at, dom, uni, confirmed, hours_signed) values
  (now() - interval '2 hours', 'mit.edu', 'MIT', true, 52.5),
  (now() - interval '9 hours', 'mit.edu', 'MIT', false, 0.4),
  (now() - interval '1 day', 'harvard.edu', 'Harvard', true, 130),
  (now() - interval '2 days', 'stanford.edu', 'Stanford', true, 3.2),
  (now() - interval '3 days', 'berkeley.edu', 'UC Berkeley', false, 22),
  (now() - interval '5 days', 'yale.edu', 'Yale', true, 75.1),
  (now() - interval '8 days', 'cmu.edu', 'Carnegie Mellon', true, 190);

-- People who pressed "Don't email me again"
insert into email_optout (email, at) values
  ('quiet1@example.edu', now() - interval '1 day'), ('quiet2@example.edu', now() - interval '3 days'), ('quiet3@example.edu', now() - interval '6 days');

-- One university not taking new organizers, and a core team address
insert into organizer_closed (dom, changed_by) values ('harvard.edu', 'Local test mode');
insert into discord_team (email) values ('core-team@example.edu');
commit;
