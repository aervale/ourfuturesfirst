-- Posters (April, 2026-12-06): a signer can download a poster for their campus. Its QR code opens a named link that
-- belongs to their university, e.g. ourfuturesfirst.org/?l=p-mit-edu, so scans and the sign-ups that follow are
-- counted per university on the admin page (Sharing > Links we hand out, and Sources). The link is made the first
-- time a confirmed signer from that university opens the poster window; everyone from the same university shares it.

create or replace function public.poster_link(p_token uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d text; u text; s text;
begin
  select dom, uni into d, u from signups where edit_token = p_token and verified_at is not null;
  if d is null or d = '' then return jsonb_build_object('error', 'not_confirmed'); end if;
  s := trim(both '-' from left('p-' || regexp_replace(lower(d), '[^a-z0-9]+', '-', 'g'), 40));
  if not exists (select 1 from links where slug = s) then
    perform throttle_check('event', 300, 50000);
    insert into links (slug, label, dom, uni, made_by) values (s, left('Poster: ' || coalesce(nullif(u, ''), d), 120), d, coalesce(u, ''), 'poster')
    on conflict (slug) do nothing;
  end if;
  return jsonb_build_object('slug', s, 'uni', coalesce(nullif(u, ''), d));
end $$;

revoke execute on function public.poster_link(uuid) from public;
grant execute on function public.poster_link(uuid) to anon, authenticated;
