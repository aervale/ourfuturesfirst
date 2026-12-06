-- UNLV students have addresses at unlv.nevada.edu. Only nevada.edu was listed, under the name of the state
-- body that runs Nevada's public colleges ("Nevada System of Higher Education"), so they were counted there.
-- unlv.nevada.edu now points at UNLV, and UNLV takes its short name like the other well-known universities.
update public.uni_domains set name = 'UNLV' where domain = 'unlv.edu';
insert into public.uni_domains (domain, name, alias_of) values ('unlv.nevada.edu', 'UNLV', 'unlv.edu')
  on conflict (domain) do update set name = excluded.name, alias_of = excluded.alias_of;
update public.signups set dom = 'unlv.edu', uni = 'UNLV' where dom = 'nevada.edu' and lower(email) like '%@unlv.nevada.edu';
update public.signups_unconfirmed set dom = 'unlv.edu', uni = 'UNLV' where dom = 'nevada.edu' and lower(email) like '%@unlv.nevada.edu';
