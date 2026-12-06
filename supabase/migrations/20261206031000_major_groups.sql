-- "Who has signed up" counts by field: two pairs are counted as one field each. "Artificial Intelligence and
-- Decision Making" (MIT's name for it) goes under "Artificial Intelligence", and "Computer Science and
-- Engineering" under "Computer Science". Only the results chart changes: each person's own entry still shows
-- the major they chose. board() is otherwise unchanged.
create or replace function public.major_group(p text) returns text language sql immutable as $$
  select case p when 'Artificial Intelligence and Decision Making' then 'Artificial Intelligence'
                when 'Computer Science and Engineering' then 'Computer Science' else p end;
$$;
revoke execute on function public.major_group(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.board()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
                         from (select major_group(major_ok) k, count(*) n from v where major_ok is not null group by 1 order by 2 desc, 1 limit 8) t), '[]'::jsonb)),
    'answers', coalesce((select jsonb_object_agg(q, o)
                         from (select q, jsonb_object_agg(a, n) o
                               from (select e.key q, e.value a, count(*) n from v, jsonb_each_text(v.answers) e where e.key !~ '_other$' group by 1, 2) x
                               group by q) y), '{}'::jsonb));
$function$;
