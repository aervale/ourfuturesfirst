-- One more page switch: the feedback stage (David, 2026-12-01). While it is on, the sharing buttons on the page (Copy and
-- Share for the personal link, Send for inviting friends, Text, WhatsApp, Threads and Instagram) are greyed out, and
-- pointing at or tapping one says we're still gathering feedback and will email them when the letter is live. Starts off.
alter table public.page_switches drop constraint page_switches_name_check;
alter table public.page_switches add constraint page_switches_name_check check (name in ('ticker', 'results', 'who', 'sharing', 'letter', 'about', 'list', 'discord', 'discord_count', 'countdown', 'faculty', 'feedback'));
insert into public.page_switches (name, shown) values ('feedback', false) on conflict (name) do nothing;
