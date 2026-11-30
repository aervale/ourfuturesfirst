-- "Other" answers can say what (April, 2026-11-30). The typed words are kept in the sign-up's answers under
-- "<question>_other" (for example "feel_other"). They are private: board(), the public results, now skips those keys,
-- so only the count of "Other" is shown. The function is otherwise exactly as in 20261130065204_test_addresses.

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
                               from (select e.key q, e.value a, count(*) n from v, jsonb_each_text(v.answers) e where e.key !~ '_other$' group by 1, 2) x
                               group by q) y), '{}'::jsonb));
$$;

