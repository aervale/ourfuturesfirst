-- One more page switch: the countdown to the letter's release (Saturday December 5, 4 PM ET), shown under the
-- headline. It starts off.
alter table public.page_switches drop constraint page_switches_name_check;
alter table public.page_switches add constraint page_switches_name_check check (name in ('ticker', 'results', 'who', 'sharing', 'letter', 'about', 'list', 'discord', 'discord_count', 'countdown'));
insert into public.page_switches (name, shown) values ('countdown', false) on conflict (name) do nothing;
