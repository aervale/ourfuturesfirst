-- April, 2026-12-09: reach counts start from the letter's release. "Joined from your link", "downstream", the
-- per-university chain, the link milestones and a university's top sharers count only sign-ups confirmed at or after
-- the release (3 PM Eastern, 2026-12-09). Nothing is erased: signups.ref_by is untouched, and changing
-- reach_start() brings the earlier counts back. Each function below is the live definition with only that test changed.
create or replace function public.reach_start() returns timestamptz
language sql immutable as $$ select timestamptz '2026-12-09 20:00:00+00' $$;

CREATE OR REPLACE FUNCTION public.entry_json(s signups)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('email', s.email, 'uni', s.uni, 'dom', s.dom, 'verified', s.verified_at is not null,
    'token', s.edit_token, 'name', s.name, 'show_name', s.show_name, 'major', s.major, 'role', s.role, 'year', s.year, 'title', s.title, 'show_info', s.show_info, 'phone', s.phone, 'sms_ok', s.sms_ok,
    'answers', s.answers, 'concern', s.concern, 'letter', s.letter, 'spread', to_jsonb(s.spread), 'ref', s.ref,
    'signed', exists (select 1 from signatures g where g.signup_id = s.id), 'comment', coalesce((select g.comment from signatures g where g.signup_id = s.id), ''),
    -- confirmed people who joined straight from this person's share link, and everyone further down the chain
    'invited', (select count(*) from signups x where x.ref_by = s.ref and x.verified_at >= reach_start()),
    'downstream', (with recursive d as (select x.ref, x.verified_at from signups x where x.ref_by = s.ref
                     union select x.ref, x.verified_at from signups x join d on x.ref_by = d.ref)
                   select count(*) from d where verified_at >= reach_start()),
    -- the same chain, counted per university, for the person's own view of the universities list
    'chain', (with recursive d as (select x.ref, x.verified_at, x.dom from signups x where x.ref_by = s.ref
                union select x.ref, x.verified_at, x.dom from signups x join d on x.ref_by = d.ref)
              select coalesce(jsonb_object_agg(dom, n), '{}'::jsonb) from (select dom, count(*) n from d where verified_at >= reach_start() group by dom) t),
    'invites', (select count(*) from invites i where i.signup_id = s.id));
$function$;

CREATE OR REPLACE FUNCTION public.link_downstream(p_ref text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive d as (
    select x.ref, x.verified_at, x.dom from signups x where p_ref <> '' and x.ref_by = p_ref
    union select x.ref, x.verified_at, x.dom from signups x join d on x.ref_by = d.ref and x.ref <> '')
  select count(*) from d where verified_at >= reach_start() and not is_test_dom(dom);
$function$;

CREATE OR REPLACE FUNCTION public.uni_top_sharers(p_dom text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'discord_id', t.discord_id, 'same', t.same, 'other', t.other) order by t.same + t.other desc, t.first), '[]'::jsonb)
  from (select case when s.show_name and not s.name_hidden then split_part(trim(s.name), ' ', 1) else '' end name,
               discord_id_of(s.id) discord_id,
               count(*) filter (where j.dom = s.dom) same, count(*) filter (where j.dom <> s.dom) other, min(s.verified_at) first
        from signups s join signups j on j.ref_by = s.ref and s.ref <> '' and j.verified_at >= reach_start() and not is_test_dom(j.dom)
        where s.dom = p_dom and s.verified_at is not null
          and not exists (select 1 from top_sharers_hidden h where h.signup_id = s.id)
          and ((s.show_name and not s.name_hidden and trim(s.name) <> '') or discord_id_of(s.id) is not null)
        group by s.id order by count(*) desc, min(s.verified_at) limit 3) t;
$function$;
