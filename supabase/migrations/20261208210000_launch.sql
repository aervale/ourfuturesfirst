-- Launch day: signing the released letter (April, 2026-12-08). DRAFT: tried on the local database only, not applied to live.
--
-- Until the page switch "launch" is on, nothing here changes what anyone sees. Once it is on:
--   * the public counts (board, recent_signups, signer_number) are signatures, not sign-ups;
--   * a sign-up that confirms its email is signed at the same moment (trigger signups_sign_on_confirm);
--   * someone who signed up earlier signs from the page (sign_letter) or by opening the link in the launch
--     email, which signs for them as the page loads (sign_with_key);
--   * a signature can carry a short public comment, shown beside the name on the public list.
-- send_launch_emails() mails everyone who confirmed before launch, 100 at a time, once each.

-- Signatures and launch emails live in their own tables: signups must keep its columns as they are, because
-- sweep_unconfirmed() copies whole rows into signups_unconfirmed and a new column there breaks every new sign-up.
create table if not exists public.signatures (
  signup_id uuid primary key references public.signups (id) on delete cascade,
  signed_at timestamptz not null default now(),
  comment text not null default '');
-- one row per person the launch email was made for; sign_key is what the link in their email carries
create table if not exists public.launch_mail (
  signup_id uuid primary key references public.signups (id) on delete cascade,
  sign_key uuid not null unique default gen_random_uuid(),
  sent_at timestamptz not null default now());
alter table public.signatures enable row level security;
alter table public.launch_mail enable row level security;
revoke all on table public.signatures, public.launch_mail from public, anon, authenticated;

alter table public.page_switches drop constraint page_switches_name_check;
alter table public.page_switches add constraint page_switches_name_check check (name in
  ('ticker', 'results', 'who', 'sharing', 'letter', 'about', 'list', 'discord', 'discord_count', 'countdown', 'faculty', 'feedback', 'launch'));
insert into public.page_switches (name, shown) values ('launch', false) on conflict (name) do nothing;

create or replace function public.launched() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select shown from page_switches where name = 'launch'), false);
$$;

-- a public comment passes the same word screen as a name (no links, no slurs); digits are allowed
create or replace function public.comment_ok(p text) returns boolean
language sql immutable set search_path = public as $$
  select name_ok(regexp_replace(coalesce(p, ''), '[0-9]', '', 'g'));
$$;

create or replace function public.signups_sign_on_confirm() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- "old" does not exist on insert, so the two cases are tested apart
  if new.verified_at is null then return null; end if;
  if tg_op = 'UPDATE' then
    if old.verified_at is not null then return null; end if;
  end if;
  if launched() then insert into signatures (signup_id, signed_at) values (new.id, new.verified_at) on conflict (signup_id) do nothing; end if;
  return null;
end $$;
drop trigger if exists signups_sign_on_confirm on public.signups;
create trigger signups_sign_on_confirm after insert or update of verified_at on public.signups
  for each row execute function public.signups_sign_on_confirm();

-- entry_json: as before, plus whether this person has signed and their public comment
create or replace function public.entry_json(s signups) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('email', s.email, 'uni', s.uni, 'dom', s.dom, 'verified', s.verified_at is not null,
    'token', s.edit_token, 'name', s.name, 'show_name', s.show_name, 'major', s.major, 'role', s.role, 'year', s.year, 'title', s.title, 'show_info', s.show_info, 'phone', s.phone, 'sms_ok', s.sms_ok,
    'answers', s.answers, 'concern', s.concern, 'letter', s.letter, 'spread', to_jsonb(s.spread), 'ref', s.ref,
    'signed', exists (select 1 from signatures g where g.signup_id = s.id), 'comment', coalesce((select g.comment from signatures g where g.signup_id = s.id), ''),
    -- confirmed people who joined straight from this person's share link, and everyone further down the chain
    'invited', (select count(*) from signups x where x.ref_by = s.ref and x.verified_at is not null),
    'downstream', (with recursive d as (select x.ref, x.verified_at from signups x where x.ref_by = s.ref
                     union select x.ref, x.verified_at from signups x join d on x.ref_by = d.ref)
                   select count(*) from d where verified_at is not null),
    -- the same chain, counted per university, for the person's own view of the universities list
    'chain', (with recursive d as (select x.ref, x.verified_at, x.dom from signups x where x.ref_by = s.ref
                union select x.ref, x.verified_at, x.dom from signups x join d on x.ref_by = d.ref)
              select coalesce(jsonb_object_agg(dom, n), '{}'::jsonb) from (select dom, count(*) n from d where verified_at is not null group by dom) t),
    'invites', (select count(*) from invites i where i.signup_id = s.id));
$$;

-- Sign from the page: someone who confirmed earlier presses "Sign the letter". Calling it again with a comment
-- changes the comment (null leaves it as it is).
create or replace function public.sign_letter(p_token uuid, p_comment text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s signups; c text := left(trim(regexp_replace(coalesce(p_comment, ''), '\s+', ' ', 'g')), 280);
begin
  if not launched() then return jsonb_build_object('error', 'not_yet'); end if;
  select * into s from signups where edit_token = p_token;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  if s.verified_at is null then return jsonb_build_object('error', 'unconfirmed'); end if;
  insert into signatures (signup_id, comment) values (s.id, c)
    on conflict (signup_id) do update set comment = case when p_comment is null then signatures.comment else excluded.comment end;
  return jsonb_build_object('entry', entry_json(s));
end $$;

-- Sign from the launch email: the link carries the person's sign_key, and opening the page signs for them and
-- signs this browser in (the entry comes back with its edit token).
create or replace function public.sign_with_key(p_key uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s signups; was boolean;
begin
  if not launched() then return jsonb_build_object('error', 'not_yet'); end if;
  select s2.* into s from signups s2 join launch_mail m on m.signup_id = s2.id where m.sign_key = p_key and s2.verified_at is not null;
  if not found then return jsonb_build_object('error', 'not_found'); end if;
  was := exists (select 1 from signatures g where g.signup_id = s.id);
  insert into signatures (signup_id) values (s.id) on conflict (signup_id) do nothing;
  return jsonb_build_object('entry', entry_json(s), 'already', was);
end $$;
revoke execute on function public.sign_letter(uuid, text), public.sign_with_key(uuid) from public;
grant execute on function public.sign_letter(uuid, text), public.sign_with_key(uuid) to anon, authenticated;
grant execute on function public.launched() to anon, authenticated;

-- board(): after launch the totals, universities, public names and "who signed" count signatures; the poll answers
-- still come from every confirmed sign-up. Names carry the public comment.
create or replace function public.board() returns jsonb
language sql stable security definer set search_path = public as $$
  with a as (
    select s.*, (select m.name from majors m where lower(m.name) = lower(s.major) limit 1) major_ok,
      case s.role when 'an undergraduate' then 'Undergraduate' when 'a graduate student' then 'Graduate student'
        when 'a postdoc' then 'Postdoc' when 'faculty' then 'Faculty' when 'staff' then 'Staff' else '' end role_label,
      case when s.role = 'an undergraduate' and s.year in ('Freshman', 'Sophomore', 'Junior', 'Senior') then s.year else '' end year_ok,
      g.comment sig_comment, case when launched() then g.signed_at else s.verified_at end at
    from signups s left join signatures g on g.signup_id = s.id where s.verified_at is not null and not is_test_dom(s.dom)),
  v as (select * from a where at is not null)
  select jsonb_build_object(
    'total', (select count(*) from v),
    'named', (select count(*) from v where show_name and name <> '' and not name_hidden),
    'unis', coalesce((select jsonb_agg(jsonb_build_object('key', t.dom, 'name', t.uni, 'n', t.n, 'day', t.d24, 'named', t.named, 'x', d.mx, 'y', d.my) order by t.n desc, t.uni)
                      from (select dom, min(uni) uni, count(*) n, count(*) filter (where at > now() - interval '24 hours') as d24, count(*) filter (where show_name and name <> '' and not name_hidden) named
                            from v group by dom) t left join uni_domains d on d.domain = t.dom), '[]'::jsonb),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'uni', uni, 'lead', lead, 'info', info, 'comment', comment) order by at desc)
                        from (select regexp_replace(trim(name), '^(\S+)\s+(?:.*\s)?(\S)\S*$', '\1 \2.') name, uni, at, ('lead' = any(spread)) lead,
                                case when show_info then concat_ws(', ',
                                  nullif(case when role in ('faculty', 'staff') and title <> '' and name_ok(title) then title when year_ok <> '' then year_ok else role_label end, ''),
                                  major_ok) else '' end info,
                                case when launched() and sig_comment <> '' and comment_ok(sig_comment) then sig_comment else '' end comment
                              from v where show_name and name <> '' and not name_hidden
                              order by at desc limit 500) t), '[]'::jsonb),
    'demo', jsonb_build_object(
      'role', coalesce((select jsonb_object_agg(k, n) from (select role_label k, count(*) n from v where role_label <> '' group by 1) t), '{}'::jsonb),
      'year', coalesce((select jsonb_object_agg(k, n) from (select year_ok k, count(*) n from v where year_ok <> '' group by 1) t), '{}'::jsonb),
      'major', coalesce((select jsonb_agg(jsonb_build_array(k, n) order by n desc, k)
                         from (select major_group(major_ok) k, count(*) n from v where major_ok is not null group by 1 order by 2 desc, 1 limit 8) t), '[]'::jsonb)),
    'answers', coalesce((select jsonb_object_agg(q, o)
                         from (select q, jsonb_object_agg(a, n) o
                               from (select e.key q, e.value a, count(*) n from a, jsonb_each_text(a.answers) e where e.key !~ '_other$' group by 1, 2) x
                               group by q) y), '{}'::jsonb));
$$;

create or replace function public.recent_signups() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (select dom, at from (select s.dom, case when launched() then g.signed_at else s.verified_at end at
                                  from signups s left join signatures g on g.signup_id = s.id
                                  where s.verified_at is not null and not is_test_dom(s.dom)) t where at is not null),
       w as (select least(24, greatest(1, ceil(extract(epoch from now() - min(at)) / 3600)))::int h from v)
  select jsonb_build_object(
    'hours', w.h,
    'people', (select count(*) from v where at > now() - make_interval(hours => w.h)),
    'unis', (select count(*) from (select dom from v group by dom having min(at) > now() - make_interval(hours => w.h)) t))
  from w;
$$;

-- the number on a signer's Instagram story: their place among signatures after launch, among sign-ups before it
create or replace function public.signer_number(p_token uuid) returns integer
language sql stable security definer set search_path = public as $$
  with t as (select o.id, o.dom, o.edit_token, case when launched() then g.signed_at else o.verified_at end at
             from signups o left join signatures g on g.signup_id = o.id where o.verified_at is not null)
  select (select count(*) from t o where o.at is not null and (not is_test_dom(o.dom) or o.id = s.id) and (o.at, o.id) <= (s.at, s.id))::int
  from t s where s.edit_token = p_token and s.at is not null;
$$;

-- The launch email for one person (April's wording, 2026-12-08, reworded that evening: why they got it, the letter,
-- the button, then the thank-you with the counts; revised again 2026-12-09, subject "[LETTER RELEASE]"; 12-09 afternoon: shorter opening, letter in plain margins, no Instagram line, About link, ruled-off poll results). p_site is where the links lead (the live site unless
-- a test says otherwise). The counts are everyone confirmed who is not a test row: students rounded down to the
-- nearest 50 ("Over 650 students"), universities exact.
create or replace function public.launch_email(s signups, p_key uuid, p_site text default 'https://ourfuturesfirst.org') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  f text := 'font-family:Georgia,''Times New Roman'',serif;';
  pr text := 'margin:0;';
  sign text := p_site || '/?sign=' || p_key;
  n_stu integer; n_uni integer;
  td text := 'font-size:17px;line-height:27px;color:#33333A;';
  p1 text := 'Thanks for your interest in our open letter! It’s ready to be signed below:';
  p3 text;
  p4 text := 'We believe that by uniting our voices, we can play a meaningful role in shaping a safer future. For more information, see our';
  -- the poll questions, worded and ordered as on the page (index.html, var Q)
  qs jsonb := '[
    {"id":"feel","q":"When you think about where AI is headed, how do you feel?","o":["Mostly excited","A mix of both","Mostly worried","Haven''t thought about it"]},
    {"id":"plans","q":"Has AI changed what you plan to study or do after you graduate?","o":["Yes, I changed my plans","I am reconsidering","No","Not sure yet"]},
    {"id":"job","q":"When do you think AI will be able to do most of an entry-level job in your field?","o":["It already can","Before I graduate","Within ten years","Later, or never"]},
    {"id":"control","q":"How likely is it that humans lose meaningful control of advanced AI in your lifetime?","o":["Very likely","Somewhat likely","Not very likely","Not at all likely"]},
    {"id":"risk","q":"Which worries you more about AI?","o":["Misuse of AI","Loss of control over AI","Both equally","Neither"]},
    {"id":"say","q":"How much say do people your age have in how AI is developed?","o":["A lot","Some","Very little","None"]}]';
  cnt jsonb; qq jsonb; opt text; ci integer; tot integer; pct integer; bar text;
  cols text[] := array['#A22C29', '#C9A227', '#17171A', '#BDBAAE'];
  ph text := ''; pt text := '';
  l1 text := 'As students, we’ve spent years planning for the future ahead. Unconstrained powerful AI casts a shadow over this future by threatening catastrophe and the disempowerment of humanity.';
  l2 text := 'We demand the U.S. government lead a global agreement preventing AI from automating its own development. We will not gamble our lives on an unsafe technological race. We must put our futures first.';
  foot text := 'You got this email because you previously signed up at ourfuturesfirst.org.';
begin
  select count(*), count(distinct o.uni) into n_stu, n_uni from signups o where o.verified_at is not null and not is_test_dom(o.dom);
  p3 := 'Again, thank you! Over ' || to_char(greatest(n_stu / 50 * 50, 50), 'FM999,999') || ' students from ' || n_uni ||
        ' universities have expressed interest and helped shape the final letter.';
  -- the poll results: every confirmed answer, as a share of those who answered that question
  select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) into cnt
  from (select e.key || '|' || e.value k, count(*) n from signups x, jsonb_each_text(x.answers) e
        where x.verified_at is not null and not is_test_dom(x.dom) group by 1) t;
  for qq in select * from jsonb_array_elements(qs) loop
    select coalesce(sum((cnt ->> ((qq ->> 'id') || '|' || v))::integer), 0) into tot from jsonb_array_elements_text(qq -> 'o') v;
    continue when tot = 0;
    bar := '';
    pt := pt || E'\n\n' || (qq ->> 'q');
    -- two columns that stack on a narrow screen (inline blocks). Each question gets a 100% stacked bar made of table
    -- cells (no pictures: many mail apps block remote images), then the legend with percentages, all counted now
    ph := ph || '<div style="display:inline-block;width:100%;max-width:282px;vertical-align:top;text-align:left;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">' ||
      '<tr><td height="44" valign="top" style="padding:22px 8px 0 8px;' || f || 'font-size:15px;line-height:22px;font-weight:600;color:#17171A;">' || html_escape(qq ->> 'q') || '</td></tr>' ||
      '<tr><td style="padding:12px 8px 10px 8px;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-radius:3px;overflow:hidden;"><tr>%%BAR%%</tr></table></td></tr>' ||
      '<tr><td style="padding:0 8px;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">';
    for opt, ci in select v, ord from jsonb_array_elements_text(qq -> 'o') with ordinality t(v, ord) loop
      pct := round(100.0 * coalesce((cnt ->> ((qq ->> 'id') || '|' || opt))::integer, 0) / tot);
      pt := pt || E'\n  ' || opt || ': ' || pct || '%';
      if pct > 0 then
        bar := bar || '<td width="' || pct || '%" height="14" bgcolor="' || cols[ci] || '" style="height:14px;line-height:14px;font-size:1px;">&nbsp;</td>';
      end if;
      ph := ph || '<tr><td width="20" valign="middle" style="padding:3px 0;"><table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr><td width="12" height="12" bgcolor="' || cols[ci] || '" style="width:12px;height:12px;line-height:12px;font-size:1px;border-radius:2px;">&nbsp;</td></tr></table></td>' ||
        '<td style="padding:3px 8px 3px 0;' || f || 'font-size:14px;line-height:20px;color:#33333A;">' || html_escape(opt) || '</td>' ||
        '<td width="46" align="right" style="padding:3px 0;' || f || 'font-size:14px;line-height:20px;font-weight:600;color:#17171A;">' || pct || '%</td></tr>';
    end loop;
    ph := replace(ph || '</table></td></tr></table></div>', '%%BAR%%', bar);
  end loop;
  if ph <> '' then
    pt := E'\n\n' || 'POLL RESULTS' || pt;
    ph := '<tr><td style="padding:40px 36px 0 36px;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr><td style="border-top:1px solid #D9D6CA;padding-top:32px;' || f ||
      'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#A22C29;">Poll results</td></tr></table></td></tr>' ||
      '<tr><td align="center" style="padding:0 28px;font-size:0;line-height:0;text-align:center;">' || ph || '</td></tr>';
  end if;
  return jsonb_build_object(
    'to', mail_to(s.email::text),
    'subject', '[LETTER RELEASE] Confirm your signature!',
    'text', p1 || E'\n\n' || '“' || l1 || E'\n\n' || l2 || '”' || E'\n\n' || 'Click here to sign: ' || sign || E'\n\n' || p3 || E'\n\n' || p4 || ' ' || p_site || E'/#about' || pt || E'\n\n' || foot,
    'html',
      '<!doctype html><html><body style="margin:0;padding:0;background:#F4F3EE;">' ||
      '<div style="display:none;max-height:0;overflow:hidden;color:#F4F3EE;">' || html_escape(p1) || '</div>' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#F4F3EE;"><tr><td align="center" style="padding:32px 16px;">' ||
      '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:640px;background:#FFFFFF;border-radius:10px;">' ||
      '<tr><td style="padding:28px 36px 0 36px;' || f || 'font-size:12px;font-weight:500;letter-spacing:2px;text-transform:uppercase;color:#A22C29;"><p style="' || pr || '">Our Futures First</p></td></tr>' ||
      '<tr><td style="padding:16px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p1) || '</p></td></tr>' ||
      '<tr><td style="padding:20px 36px 0 36px;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>' ||
      '<td align="left" style="padding:4px 28px;text-align:left;' || f || 'font-size:17px;line-height:27px;color:#17171A;">' ||
      '<p style="' || pr || '">“' || html_escape(l1) || '</p><p style="margin:14px 0 0 0;">' || html_escape(l2) || '”</p></td></tr></table></td></tr>' ||
      '<tr><td align="center" style="padding:28px 36px 0 36px;"><table role="presentation" align="center" cellpadding="0" cellspacing="0" border="0" style="margin:0 auto;"><tr>' ||
      '<td bgcolor="#A22C29" align="center" style="border-radius:4px;"><a href="' || replace(sign, '&', '&amp;') || '" style="display:inline-block;min-width:240px;padding:20px 52px;' || f || 'font-size:17px;font-weight:600;letter-spacing:2.5px;text-transform:uppercase;color:#FFFFFF;text-decoration:none;border-radius:4px;text-align:center;">Click here to sign</a></td>' ||
      '</tr></table></td></tr>' ||
      '<tr><td style="padding:28px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p3) || '</p></td></tr>' ||
      '<tr><td style="padding:14px 36px 0 36px;' || f || td || '"><p style="' || pr || '">' || html_escape(p4) || ' <a href="' || p_site || '/#about" style="color:#A22C29;">About page</a>.</p></td></tr>' || ph ||
      '<tr><td align="center" style="padding:24px 36px 32px 36px;text-align:center;' || f || 'font-size:14px;line-height:22px;color:#55555C;"><p style="' || pr || '">' || html_escape(foot) || '</p></td></tr>' ||
      '</table></td></tr></table></body></html>');
end $$;
revoke execute on function public.launch_email(signups, uuid, text) from public, anon, authenticated;

-- Send the launch email to people who confirmed and have not been sent it, up to 100 a call (one Resend batch
-- request), oldest first. p_test: only the test addresses (0@david.test and the like), to see it in a real inbox
-- before everyone gets it. Run it again until "left" is 0. Admins only.
create or replace function public.send_launch_emails(p_max integer default 100, p_test boolean default false) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare k text; n integer; mails jsonb; n_left integer;
begin
  if not (is_admin() or current_user in ('postgres', 'service_role')) then raise exception 'not_admin'; end if;
  if not launched() then return jsonb_build_object('error', 'not_launched'); end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off'); end if;
  with pick as (select s.id from signups s
                where s.verified_at is not null and is_test_dom(s.dom) = p_test and mail_to(s.email::text) is not null
                  and not exists (select 1 from launch_mail m where m.signup_id = s.id)
                  and not exists (select 1 from signatures g where g.signup_id = s.id)
                order by s.verified_at limit least(greatest(p_max, 1), 100) for update of s skip locked),
       made as (insert into launch_mail (signup_id) select id from pick returning signup_id, sign_key)
  select count(*), jsonb_agg(jsonb_build_object('from', 'Our Futures First <contact@ourfuturesfirst.org>', 'reply_to', 'contact@ourfuturesfirst.org',
           'to', jsonb_build_array(e ->> 'to'), 'subject', e ->> 'subject', 'text', e ->> 'text', 'html', e ->> 'html'))
    into n, mails
  from made join signups s on s.id = made.signup_id, lateral launch_email(s, made.sign_key) e;
  if n = 0 then return jsonb_build_object('sent', 0, 'left', 0); end if;
  perform net.http_post(url := 'https://api.resend.com/emails/batch',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'), body := mails);
  select count(*) into n_left from signups s where s.verified_at is not null and is_test_dom(s.dom) = p_test
    and not exists (select 1 from launch_mail m where m.signup_id = s.id) and not exists (select 1 from signatures g where g.signup_id = s.id);
  return jsonb_build_object('sent', n, 'left', n_left);
end $$;
revoke execute on function public.send_launch_emails(integer, boolean) from public, anon;
grant execute on function public.send_launch_emails(integer, boolean) to authenticated;
