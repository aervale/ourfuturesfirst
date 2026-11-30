-- Inviting friends now says who was invited and who was skipped, by address, so the page can confirm it.
-- `sent`: addresses that get an invitation. `skipped`: addresses already invited, already signed up, or opted out,
-- all reported the same way ("already invited or signed up") so the sender can't tell which. `over`: addresses left
-- out because the sender reached 20. Only `sent` counts toward the 20, as before.
create or replace function public.send_invites_unlimited(p_token uuid, p_emails text[], p_named boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r signups; have int; added int := 0; e text; sent text[] := '{}'; skipped text[] := '{}'; over text[] := '{}';
begin
  select * into r from signups where edit_token = p_token;
  if not found then raise exception 'not_found'; end if;
  if r.verified_at is null then raise exception 'not_confirmed'; end if;
  select count(*) into have from invites where signup_id = r.id;
  foreach e in array coalesce(p_emails, '{}') loop
    e := lower(trim(e));
    continue when e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' or length(e) > 160 or e = lower(r.email::text) or e = any(sent || skipped || over);
    -- one invitation per address, ever; none to people who signed up or asked us not to email them
    if exists (select 1 from invites x where x.email = e::citext)
       or exists (select 1 from signups x where x.email = e::citext)
       or exists (select 1 from email_optout x where x.email = e::citext) then
      skipped := skipped || e;
      continue;
    end if;
    if have + added >= 20 then over := over || e; continue; end if;
    insert into invites (signup_id, email, named) values (r.id, e, coalesce(p_named, true)) on conflict do nothing;
    if found then added := added + 1; sent := sent || e; else skipped := skipped || e; end if;
  end loop;
  return jsonb_build_object('added', added, 'skipped', cardinality(skipped), 'total', have + added, 'limit', 20,
    'sent', to_jsonb(sent), 'skipped_emails', to_jsonb(skipped), 'over', to_jsonb(over));
end $$;
revoke execute on function public.send_invites_unlimited(uuid, text[], boolean) from public, anon, authenticated;

