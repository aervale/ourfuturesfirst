-- Test addresses: 0@david.test to 999@david.test and 0@april.test to 999@april.test sign up like anyone else, so the
-- experience can be tried end to end, but they never count toward anything public (totals, map, people list, poll
-- results, recent sign-ups, signer numbers, Discord counts). Share links still count for them (reach and chain).
-- Their emails (confirmation, sign-in, Discord codes, invitations) go to a real inbox per domain, kept in
-- `test_inboxes`. Those addresses are private and are added by hand on live, never in this repo:
--   insert into test_inboxes (dom, forward_to) values ('david.test', '<address>'), ('april.test', '<address>');

create or replace function public.is_test_dom(p_dom text) returns boolean
language sql immutable set search_path = public as $$
  select lower(coalesce(p_dom, '')) in ('david.test', 'april.test');
$$;
create or replace function public.is_test_email(p_email text) returns boolean
language sql immutable set search_path = public as $$
  select is_test_dom(split_part(trim(coalesce(p_email, '')), '@', 2));
$$;

create table if not exists public.test_inboxes (
  dom        text primary key check (is_test_dom(dom)),
  forward_to citext not null
);
alter table public.test_inboxes enable row level security;
revoke all on table public.test_inboxes from anon, authenticated;

-- Where an email to this address really goes: itself, or a test domain's inbox (null if none is set, so nothing is sent).
create or replace function public.mail_to(p_email text) returns text
language sql stable security definer set search_path = public as $$
  select case when is_test_email(p_email)
              then (select forward_to::text from test_inboxes where dom = lower(split_part(trim(p_email), '@', 2)))
              else p_email end;
$$;
revoke execute on function public.mail_to(text) from public, anon, authenticated;

insert into public.uni_domains (domain, name) values ('david.test', 'Test University (David)'), ('april.test', 'Test University (April)')
  on conflict (domain) do nothing;

-- Test addresses must be a number from 0 to 999 before the @.
create or replace function public.lookup_uni(p_email text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare d text; l text[]; n int; s text; nm text; al text;
begin
  d := lower(split_part(trim(p_email), '@', 2));
  if d !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' then return null; end if;
  if is_test_dom(d) and split_part(trim(p_email), '@', 1) !~ '^(0|[1-9][0-9]{0,2})$' then return null; end if;
  l := string_to_array(d, '.'); n := array_length(l, 1);
  for i in 1..n-1 loop
    s := array_to_string(l[i:n], '.');
    select name, alias_of into nm, al from uni_domains where domain = s;
    if found then
      if al is not null then select domain, name into s, nm from uni_domains where domain = al; end if;
      return jsonb_build_object('dom', s, 'name', nm);
    end if;
  end loop;
  if l[n] <> 'edu' then return null; end if;
  s := array_to_string(l[n-1:n], '.');
  return jsonb_build_object('dom', s, 'name', s);
end $$;

-- The public board leaves test sign-ups out (the only change is the last line of `v`).
create or replace function public.board() returns jsonb
language sql stable security definer set search_path = public as $$
  with v as (
    select s.*, (select m.name from majors m where lower(m.name) = lower(s.major) limit 1) major_ok,
      case s.role when 'an undergraduate' then 'Undergraduate' when 'a graduate student' then 'Graduate student'
        when 'a postdoc' then 'Postdoc' when 'faculty' then 'Faculty' when 'staff' then 'Staff' else '' end role_label,
      case when s.role = 'an undergraduate' and s.year in ('Freshman', 'Sophomore', 'Junior', 'Senior') then s.year else '' end year_ok
    from signups s where s.verified_at is not null and not is_test_dom(s.dom))
  select jsonb_build_object(
    'total', (select count(*) from v),
    'named', (select count(*) from v where show_name and name <> '' and not name_hidden),
    'unis', coalesce((select jsonb_agg(jsonb_build_object('key', t.dom, 'name', t.uni, 'n', t.n, 'day', t.d24, 'named', t.named, 'x', d.mx, 'y', d.my) order by t.n desc, t.uni)
                      from (select dom, min(uni) uni, count(*) n, count(*) filter (where verified_at > now() - interval '24 hours') as d24, count(*) filter (where show_name and name <> '' and not name_hidden) named
                            from v group by dom) t left join uni_domains d on d.domain = t.dom), '[]'::jsonb),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'uni', uni, 'lead', lead, 'info', info) order by verified_at desc)
                        from (select regexp_replace(trim(name), '^(\S+)\s+(?:.*\s)?(\S)\S*$', '\1 \2.') name, uni, verified_at, ('lead' = any(spread)) lead,
                                case when show_info then concat_ws(', ',
                                  nullif(case when role in ('faculty', 'staff') and title <> '' and name_ok(title) then title when year_ok <> '' then year_ok else role_label end, ''),
                                  major_ok) else '' end info
                              from v where show_name and name <> '' and not name_hidden
                              order by verified_at desc limit 500) t), '[]'::jsonb),
    'demo', jsonb_build_object(
      'role', coalesce((select jsonb_object_agg(k, n) from (select role_label k, count(*) n from v where role_label <> '' group by 1) t), '{}'::jsonb),
      'year', coalesce((select jsonb_object_agg(k, n) from (select year_ok k, count(*) n from v where year_ok <> '' group by 1) t), '{}'::jsonb),
      'major', coalesce((select jsonb_agg(jsonb_build_array(k, n) order by n desc, k)
                         from (select major_ok k, count(*) n from v where major_ok is not null group by 1 order by 2 desc, 1 limit 8) t), '[]'::jsonb)),
    'answers', coalesce((select jsonb_object_agg(q, o)
                         from (select q, jsonb_object_agg(a, n) o
                               from (select e.key q, e.value a, count(*) n from v, jsonb_each_text(v.answers) e group by 1, 2) x
                               group by q) y), '{}'::jsonb));
$$;

-- A test sign-up's story number counts the real sign-ups before it, plus itself; real numbers ignore test sign-ups.
create or replace function public.signer_number(p_token uuid) returns int
language sql stable security definer set search_path = public as $$
  select (select count(*) from signups o
          where o.verified_at is not null and (not is_test_dom(o.dom) or o.id = s.id)
            and (o.verified_at, o.id) <= (s.verified_at, s.id))::int
  from signups s where s.edit_token = p_token and s.verified_at is not null;
$$;

-- The confirmation or sign-in email for a test address, sent to its inbox. Called only by the `test-link` function,
-- which makes the one-time token with Supabase's own admin API; the page's normal sign-in is never used for test
-- addresses (their domain has no mail server). The link goes back to the site the request came from.
create or replace function public.send_test_link(p_email text, p_hash text, p_site text, p_signin boolean) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare k text; to_ text := mail_to(p_email); link text;
begin
  if not is_test_email(p_email) or lookup_uni(p_email) is null or to_ is null then return false; end if;
  if p_site !~ '^(https://ourfuturesfirst\.org|http://(localhost|127\.0\.0\.1):[0-9]{2,5})$' then return false; end if;
  if p_hash !~ '^[0-9a-f]{20,}$' then return false; end if;
  perform throttle_check('testlink', 40, 400);
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return false; end if;
  link := p_site || '/?token_hash=' || p_hash || '&type=magiclink' || case when p_signin then '&signin=1' else '' end;
  perform net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <contact@ourfuturesfirst.org>',
      'to', jsonb_build_array(to_),
      'subject', '[' || p_email || '] ' || case when p_signin then 'Your sign-in link for Our Futures First' else 'Your answers for the student open letter on AI' end,
      'text', 'Test address ' || p_email || E'\n\n' || case when p_signin then 'Open your sign-up: ' else 'Count my answers: ' end || link,
      'html', '<p style="color:#777;font-size:13px">Test address ' || html_escape(p_email) || '</p><p><a href="' || replace(link, '&', '&amp;') || '">' ||
              case when p_signin then 'Open my sign-up' else 'Count my answers' end || '</a></p>'));
  return true;
end $$;
revoke execute on function public.send_test_link(text, text, text, boolean) from public, anon, authenticated;
grant execute on function public.send_test_link(text, text, text, boolean) to service_role;

-- Discord codes and invitations to test addresses go to the test inbox (copies of the latest versions; only the
-- recipient, and a subject prefix for codes, change).
create or replace function public.discord_start(p_discord_id text, p_email text, p_intro text, p_lead boolean default null) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  e text := lower(trim(coalesce(p_email, ''))); i text := left(trim(coalesce(p_intro, '')), 1000); u jsonb; k text; code text;
begin
  if p_discord_id !~ '^[0-9]{5,25}$' then return jsonb_build_object('error', 'bad_request'); end if;
  if e !~ '^[^\s@]+@[^\s@]+$' or length(e) > 160 then return jsonb_build_object('error', 'bad_email'); end if;
  if char_length(i) < 20 then return jsonb_build_object('error', 'short_intro'); end if;
  u := lookup_uni(e);
  if u is null then return jsonb_build_object('error', 'not_university'); end if;
  -- organizers write at least 100 characters: those who chose "organizer" in Discord, or (no choice made, the old
  -- button) whose confirmed sign-up offered to organize
  if char_length(i) < 100 and (p_lead or (p_lead is null and exists (select 1 from signups x where x.email = e::citext and x.verified_at is not null and 'lead' = any(x.spread)))) then
    return jsonb_build_object('error', 'short_organizer_intro', 'have', char_length(i));
  end if;

  delete from discord_asks where at < now() - interval '1 day';
  if (select count(*) from discord_asks where discord_id = p_discord_id and at > now() - interval '1 hour') >= 5
     or (select count(*) from discord_asks where email = e and at > now() - interval '1 hour') >= 3
     or (select count(*) from discord_asks where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;

  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into discord_asks (discord_id, email) values (p_discord_id, e);
  insert into discord_codes (discord_id, email, code_hash, intro, lead) values (p_discord_id, e, discord_code_hash(p_discord_id, code), i, p_lead)
    on conflict (discord_id) do update set email = excluded.email, code_hash = excluded.code_hash, intro = excluded.intro, lead = excluded.lead, tries = 0, created_at = now();

  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off', 'uni', u->>'name'); end if;
  -- a test address's code goes to its domain's inbox; with none set, it is as if mail were off
  if mail_to(e) is null then return jsonb_build_object('error', 'mail_off', 'uni', u->>'name'); end if;

  perform net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <contact@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(mail_to(e)),
      'subject', case when is_test_email(e) then '[' || e || '] ' else '' end || code || ' is your Our Futures First Discord code',
      'text',
        'Your code for the Our Futures First Discord server: ' || code || E'\n\n' ||
        'Type it into Discord to join the chat for ' || (u->>'name') || '. It works for an hour.' || E'\n\n' ||
        'Someone typed this address in our Discord server. If this wasn''t you, you can safely ignore this email.',
      'html',
        '<p>Your code for the Our Futures First Discord server:</p>' ||
        '<p style="font-size:28px;font-weight:700;letter-spacing:4px">' || code || '</p>' ||
        '<p>Type it into Discord to join the chat for ' || html_escape(u->>'name') || '. It works for an hour.</p>' ||
        '<p style="color:#777;font-size:13px">Someone typed this address in our Discord server. If this wasn''t you, you can safely ignore this email.</p>')
  );
  return jsonb_build_object('ok', true, 'uni', u->>'name');
end $$;

create or replace function public.send_invite_email(p_id uuid) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  i invites; s signups; k text; who text; link text; unsub text; body text; txt text; rid bigint;
begin
  select * into i from invites where id = p_id;
  if not found or i.sent_at is not null then return false; end if;
  -- one invitation per address, ever, and none to someone who has signed up or opted out. Skipped invitations are
  -- marked sent with no request number.
  if exists (select 1 from invites x where x.email = i.email and x.id <> i.id and x.sent_at is not null)
     or exists (select 1 from signups x where x.email = i.email::text)
     or exists (select 1 from email_optout x where x.email = i.email) then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  -- an invitation to a test address goes to that domain's inbox; with none set, it is skipped like an opt-out
  if mail_to(i.email::text) is null then
    update invites set sent_at = now(), request_id = null where id = p_id;
    return false;
  end if;
  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return false; end if;
  select * into s from signups where id = i.signup_id;
  -- the sender's full name, or no name at all: only if they chose to be named, and only if it passes the same screen
  -- as the public list
  who := case when i.named and s.name <> '' and name_ok(s.name) then regexp_replace(trim(s.name), '\s+', ' ', 'g') else '' end;
  link := 'https://ourfuturesfirst.org/?r=' || s.ref || '&s=e';
  unsub := 'https://ourfuturesfirst.org/?unsub=' || unsub_key(i.email::text);
  body :=
    '<p>' || case when who <> '' then html_escape(who) || ' at ' || html_escape(s.uni) else 'Someone at ' || html_escape(s.uni) end ||
    ' thought you would want to hear about this.</p>' ||
    '<p>Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. ' ||
    'Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.</p>' ||
    '<p><a href="' || replace(link, '&', '&amp;') || '">Add your voice</a></p>' ||
    '<p style="color:#777;font-size:13px">You got this one email because ' || case when who <> '' then html_escape(who) else 'someone' end ||
    ' typed your address on ourfuturesfirst.org. We will not email you again unless you sign up yourself. ' ||
    '<a href="' || unsub || '" style="color:#777">Don''t email me again</a></p>';
  txt :=
    case when who <> '' then who || ' at ' || s.uni else 'Someone at ' || s.uni end || ' thought you would want to hear about this.' || E'\n\n' ||
    'Students at U.S. universities are writing an open letter on regulating the development of AI, and we want as many voices as possible in it. ' ||
    'Tell us what you think in a two-minute form, and we will let you know when the letter is ready to sign.' || E'\n\n' ||
    'Add your voice: ' || link || E'\n\n' ||
    'You got this one email because ' || case when who <> '' then who else 'someone' end || ' typed your address on ourfuturesfirst.org. ' ||
    'We will not email you again unless you sign up yourself. To make sure of it: ' || unsub;
  select net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <invites@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(mail_to(i.email::text)),
      'subject', case when who <> '' then who || ' invited you to help write an open letter on AI' else 'You''re invited to help write an open letter on AI' end,
      'headers', jsonb_build_object('List-Unsubscribe', '<' || unsub || '>'),
      'html', body,
      'text', txt)
  ) into rid;
  update invites set sent_at = now(), request_id = rid where id = p_id;
  return true;
end $$;
