-- all_names(): every public name on the list, newest first, in the same shape as board()'s 'people'.
-- board() only carries the newest 500 (and every visitor reloads it every 30 seconds), so older signers could not be
-- found by the search box or by clicking their university. The page asks for this once, when someone searches.
-- Read-only; shows nothing that board() does not already show for the newest 500.
create or replace function public.all_names() returns jsonb
language sql stable security definer set search_path = public as $$
  with a as (
    select s.*, (select m.name from majors m where lower(m.name) = lower(s.major) limit 1) major_ok,
      case s.role when 'an undergraduate' then 'Undergraduate' when 'a graduate student' then 'Graduate student'
        when 'a postdoc' then 'Postdoc' when 'faculty' then 'Faculty' when 'staff' then 'Staff' else '' end role_label,
      case when s.role = 'an undergraduate' and s.year in ('Freshman', 'Sophomore', 'Junior', 'Senior') then s.year else '' end year_ok,
      g.comment sig_comment, case when launched() then g.signed_at else s.verified_at end at
    from signups s left join signatures g on g.signup_id = s.id where s.verified_at is not null and not is_test_dom(s.dom)),
  v as (select * from a where at is not null)
  select coalesce((select jsonb_agg(jsonb_build_object('name', name, 'uni', uni, 'lead', lead, 'info', info, 'comment', comment) order by at desc)
                   from (select regexp_replace(trim(name), '^(\S+)\s+(?:.*\s)?(\S)\S*$', '\1 \2.') name, uni, at, ('lead' = any(spread)) lead,
                           case when show_info then concat_ws(', ',
                             nullif(case when role in ('faculty', 'staff') and title <> '' and name_ok(title) then title when year_ok <> '' then year_ok else role_label end, ''),
                             major_ok) else '' end info,
                           case when launched() and sig_comment <> '' and comment_ok(sig_comment) then sig_comment else '' end comment
                         from v where show_name and name <> '' and not name_hidden) t), '[]'::jsonb);
$$;
revoke all on function public.all_names() from public;
grant execute on function public.all_names() to anon, authenticated;
