-- Two universities with signatures had no map position, so the map drew no star for them (April, 2026-12-12).
-- WashU sits in St. Louis beside Saint Louis University (599,303); Dallas County Community College is now
-- Dallas College, which already has a position (483,441). Same grid as the rest: Albers USA, 975 by 610.
update public.uni_domains set mx = 598, my = 303 where domain = 'wustl.edu' and mx is null;
update public.uni_domains set mx = 483, my = 441 where domain = 'dcccd.edu' and mx is null;
