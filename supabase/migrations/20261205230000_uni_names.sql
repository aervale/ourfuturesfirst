-- University names, one style: the short name people actually say ("UC Santa Barbara", "Ohio State", "UVA"),
-- the way MIT, NYU, Yale and UC Berkeley were already written. Before this only a few dozen well-known
-- universities had short names and the rest had the long directory name, so the lists mixed
-- "University of California, Santa Barbara" with "UC Berkeley", and "University of Virginia, Charlottesville"
-- with "UIUC". The spellings follow aisafetyseeding.org where it lists the university. Everything is matched
-- by email domain, never by name, so this only changes what is shown.
update public.uni_domains u set name = v.name from (values
  ('ucsb.edu','UC Santa Barbara'), ('uci.edu','UC Irvine'), ('ucdavis.edu','UC Davis'), ('ucr.edu','UC Riverside'),
  ('ucsc.edu','UC Santa Cruz'), ('ucmerced.edu','UC Merced'), ('ucsf.edu','UCSF'),
  ('virginia.edu','UVA'), ('osu.edu','Ohio State'), ('nd.edu','Notre Dame'), ('wustl.edu','WashU'),
  ('unc.edu','UNC Chapel Hill'), ('tamu.edu','Texas A&M'), ('psu.edu','Penn State'), ('msu.edu','Michigan State'),
  ('fsu.edu','Florida State'), ('ncsu.edu','NC State'), ('ncat.edu','NC A&T'), ('kent.edu','Kent State'),
  ('uconn.edu','UConn'), ('umass.edu','UMass Amherst'), ('umb.edu','UMass Boston'), ('utdallas.edu','UT Dallas'),
  ('byu.edu','BYU'), ('rpi.edu','RPI'), ('colorado.edu','CU Boulder'),
  ('stonybrook.edu','Stony Brook'), ('binghamton.edu','Binghamton'), ('buffalo.edu','University at Buffalo'),
  ('wm.edu','William & Mary'), ('wlu.edu','Washington and Lee'), ('case.edu','Case Western'),
  ('gwu.edu','George Washington'), ('wfu.edu','Wake Forest'), ('loyola.edu','Loyola Maryland'),
  ('bloomington.iu.edu','Indiana University'), ('uark.edu','University of Arkansas'),
  ('ua.edu','University of Alabama'), ('utk.edu','University of Tennessee'), ('unl.edu','University of Nebraska-Lincoln'),
  ('emory.edu','Emory'), ('georgetown.edu','Georgetown'), ('howard.edu','Howard'), ('rutgers.edu','Rutgers'),
  ('lehigh.edu','Lehigh'), ('pepperdine.edu','Pepperdine'), ('villanova.edu','Villanova'), ('brandeis.edu','Brandeis'),
  ('tulane.edu','Tulane'), ('chapman.edu','Chapman'), ('drexel.edu','Drexel'), ('depaul.edu','DePaul'),
  ('syracuse.edu','Syracuse'), ('baylor.edu','Baylor'), ('clemson.edu','Clemson'), ('auburn.edu','Auburn'),
  ('temple.edu','Temple'), ('fordham.edu','Fordham'),
  ('williams.edu','Williams'), ('swarthmore.edu','Swarthmore'), ('bowdoin.edu','Bowdoin'), ('pomona.edu','Pomona'),
  ('carleton.edu','Carleton'), ('hmc.edu','Harvey Mudd'), ('barnard.edu','Barnard'), ('davidson.edu','Davidson'),
  ('grinnell.edu','Grinnell'), ('hamilton.edu','Hamilton'), ('middlebury.edu','Middlebury'), ('smith.edu','Smith'),
  ('vassar.edu','Vassar'), ('wesleyan.edu','Wesleyan'), ('colgate.edu','Colgate'), ('bates.edu','Bates'),
  ('colby.edu','Colby'),
  -- cmc.edu is Claremont McKenna's email domain; the directory had it as another college
  ('cmc.edu','Claremont McKenna'), ('claremontmckenna.edu','Claremont McKenna')
) as v(domain, name) where u.domain = v.domain;
update public.uni_domains set alias_of = 'cmc.edu' where domain = 'claremontmckenna.edu';

-- the name is also copied onto each row that belongs to a university: bring those copies in line
update public.signups s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.signups_unconfirmed s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.supporters s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.links s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.removals s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.discord_members s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.discord_requests s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
update public.discord_unis s set uni = d.name from public.uni_domains d where d.domain = s.dom and s.uni is distinct from d.name;
