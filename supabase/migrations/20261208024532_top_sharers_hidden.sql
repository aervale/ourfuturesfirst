-- People left out of the campus posts' "Top sharers" list (David 12-08: himself and April, the co-leads, at MIT).
-- Rows are added by hand on live, by sign-up id, so nobody's details sit in this public repo.
create table if not exists public.top_sharers_hidden (
  signup_id uuid primary key references public.signups(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.top_sharers_hidden enable row level security;

create or replace function public.uni_top_sharers(p_dom text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'discord_id', t.discord_id, 'same', t.same, 'other', t.other) order by t.same + t.other desc, t.first), '[]'::jsonb)
  from (select case when s.show_name and not s.name_hidden then split_part(trim(s.name), ' ', 1) else '' end name,
               discord_id_of(s.id) discord_id,
               count(*) filter (where j.dom = s.dom) same, count(*) filter (where j.dom <> s.dom) other, min(s.verified_at) first
        from signups s join signups j on j.ref_by = s.ref and s.ref <> '' and j.verified_at is not null and not is_test_dom(j.dom)
        where s.dom = p_dom and s.verified_at is not null
          and not exists (select 1 from top_sharers_hidden h where h.signup_id = s.id)
          and ((s.show_name and not s.name_hidden and trim(s.name) <> '') or discord_id_of(s.id) is not null)
        group by s.id order by count(*) desc, min(s.verified_at) limit 3) t;
$$;
revoke all on function public.uni_top_sharers(text) from public, anon, authenticated;
grant execute on function public.uni_top_sharers(text) to service_role;

