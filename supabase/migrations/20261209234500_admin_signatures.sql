-- David, 2026-12-09: the admin page's "Before launch / After launch" switch.
-- released_at() is the record of the exact moment the letter was released: the time the `launch` page switch went on
-- (page_switches.changed_at as it stood on live, 3:11:23 PM Eastern; the first signature came 17 seconds later).
-- It is written down here so that turning the switch off and on again never moves it.
-- (reach_start(), April's, stays at 3 PM: it is what the public reach numbers count from.)
create or replace function public.released_at() returns timestamptz
language sql immutable as $$ select timestamptz '2026-12-09 20:11:23.585419+00' $$;

-- Read-only, admins only: the release time and who has signed when, as [sign-up id, epoch seconds].
create or replace function public.admin_signatures() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'not_admin'; end if;
  return jsonb_build_object(
    'released_at', extract(epoch from released_at()),
    'sigs', coalesce((select jsonb_agg(jsonb_build_array(g.signup_id, extract(epoch from g.signed_at)::bigint) order by g.signed_at) from signatures g), '[]'::jsonb));
end $$;
revoke execute on function public.released_at(), public.admin_signatures() from public, anon, authenticated;
grant execute on function public.admin_signatures() to authenticated;
