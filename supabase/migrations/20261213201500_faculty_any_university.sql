-- 2026-12-13 David: faculty at any university in the world can endorse, not only the listed U.S. ones.
-- Endorsements only: student sign-ups and signing still need a listed U.S. university address.
-- An address at a listed university works as before. Any other address is accepted when the person also names
-- their university (p->>'university'); without it support_start answers need_uni and the page asks for it.
-- Personal mail providers and test domains are still turned away (not_university). Admins check each person by
-- hand before they are listed, as before; dom is then the address's own domain and uni is what the person typed.
-- Rewrites support_start in place from its live definition (see shared-context: copy from live, not old files).
do $do$
declare d text := pg_get_functiondef('public.support_start(jsonb)'::regprocedure); n text; m text;
begin
  n := replace(d, $a$  de text := left(regexp_replace(trim(coalesce(p->>'department', '')), '\s+', ' ', 'g'), 120);$a$,
                  $a$  de text := left(regexp_replace(trim(coalesce(p->>'department', '')), '\s+', ' ', 'g'), 120);
  un text := left(regexp_replace(trim(coalesce(p->>'university', '')), '\s+', ' ', 'g'), 120);
  dm text := split_part(e, '@', 2);$a$);
  if n = d then raise exception 'declarations not found'; end if;
  m := replace(n, $a$  if u is null then return jsonb_build_object('error', 'not_university'); end if;$a$,
                  $a$  if u is null then
    if dm !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' then return jsonb_build_object('error', 'bad_email'); end if;
    if is_test_dom(dm) or dm ~ '^(gmail|googlemail|yahoo|ymail|outlook|hotmail|live|msn|icloud|me|mac|aol|proton|protonmail|pm|gmx|mail|yandex|zoho|qq|163|126|sina|naver|web|t-online|fastmail|hey|duck|duckduckgo)\.(com|net|org|me|de|fr|it|es|ch|ru|ca|uk|jp|in|cn|co\.[a-z]{2}|com\.[a-z]{2})$' then
      return jsonb_build_object('error', 'not_university');
    end if;
    if char_length(un) < 2 then return jsonb_build_object('error', 'need_uni'); end if;
    if not name_ok(un) then return jsonb_build_object('error', 'not_allowed'); end if;
    u := jsonb_build_object('dom', dm, 'name', un);
  end if;$a$);
  if m = n then raise exception 'university check not found'; end if;
  n := replace(m, $a$      approved_at = case when (supporters.name, supporters.title, supporters.department)
                              is distinct from (excluded.name, excluded.title, excluded.department)$a$,
                  $a$      approved_at = case when (supporters.name, supporters.title, supporters.department, supporters.uni)
                              is distinct from (excluded.name, excluded.title, excluded.department, excluded.uni)$a$);
  if n = m then raise exception 'approval reset not found'; end if;
  m := replace(n, $a$      name = excluded.name, title = excluded.title, department = excluded.department$a$,
                  $a$      name = excluded.name, title = excluded.title, department = excluded.department, dom = excluded.dom, uni = excluded.uni$a$);
  if m = n then raise exception 'update list not found'; end if;
  execute m;
end $do$;
