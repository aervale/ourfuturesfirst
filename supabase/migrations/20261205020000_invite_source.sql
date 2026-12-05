-- Which box an invitation came from (April, 2026-12-05). There are two ways to invite someone: the
-- "Anyone else who'd be interested?" field on the sign-up form (sent when the person confirms their email) and the
-- "email your friends" box in the sharing section. Both call send_invites; until now nothing told them apart.
-- invites.src is 'form', 'box', or '' (unknown: everything before this change, and pages still open from before it).
-- The functions gain a fourth argument with a default, so a page that sends three still works.
-- NOT YET APPLIED TO LIVE.

alter table public.invites add column if not exists src text not null default '';

drop function if exists public.send_invites(uuid, text[], boolean);
drop function if exists public.send_invites_unlimited(uuid, text[], boolean);

create function public.send_invites_unlimited(p_token uuid, p_emails text[], p_named boolean default true, p_src text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare r signups; w text := case when p_src in ('form', 'box') then p_src else '' end; have int; added int := 0; e text; sent text[] := '{}'; skipped text[] := '{}'; over text[] := '{}';
begin
  select * into r from signups where edit_token = p_token;
  if not found then raise exception 'not_found'; end if;
  if r.verified_at is null then raise exception 'not_confirmed'; end if;
  select count(*) into have from invites where signup_id = r.id;
  foreach e in array coalesce(p_emails, '{}') loop
    e := lower(trim(e));
    continue when e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 or e = lower(r.email::text) or e = any(sent || skipped || over);
    -- one invitation per inbox, ever (see invite_sent); none to people who signed up or asked us not to email them
    if exists (select 1 from invite_sent x where x.h = invite_hash(e))
       or exists (select 1 from invites x where email_key(x.email::text) = email_key(e))
       or exists (select 1 from signups x where email_key(x.email::text) = email_key(e))
       or exists (select 1 from email_optout x where email_key(x.email::text) = email_key(e)) then
      skipped := skipped || e;
      continue;
    end if;
    if have + added >= 20 then over := over || e; continue; end if;
    insert into invites (signup_id, email, named, src) values (r.id, e, coalesce(p_named, true), w) on conflict do nothing;
    if found then added := added + 1; sent := sent || e; else skipped := skipped || e; end if;
  end loop;
  return jsonb_build_object('added', added, 'skipped', cardinality(skipped), 'total', have + added, 'limit', 20,
    'sent', to_jsonb(sent), 'skipped_emails', to_jsonb(skipped), 'over', to_jsonb(over));
end $$;
revoke execute on function public.send_invites_unlimited(uuid, text[], boolean, text) from public, anon, authenticated;

create function public.send_invites(p_token uuid, p_emails text[], p_named boolean default true, p_src text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform throttle_check('invite', 40, 2000);
  return send_invites_unlimited(p_token, p_emails, p_named, p_src);
end $$;
revoke execute on function public.send_invites(uuid, text[], boolean, text) from public;
grant execute on function public.send_invites(uuid, text[], boolean, text) to anon, authenticated;
