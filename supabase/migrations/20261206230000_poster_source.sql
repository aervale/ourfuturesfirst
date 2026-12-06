-- Campus posters carry the signer's personal link tagged s=p (David, 2026-12-06), counted as "Campus poster" on the
-- admin page. log_event is as before with 'p' (poster) added: opens of ?r=<ref>&s=p links keep their channel, and
-- opening the poster window counts as a share-button press of kind 'poster'. Visits and sign-ups already keep any
-- one-letter s= tag, so Sources works without this; it only adds the Sharing tab's shares and opens for posters.
create or replace function public.log_event(p_kind text, p_ref text, p_src text default '') returns void
language plpgsql security definer set search_path = public as $$
declare v text := case p_src when 't' then 'text' when 'w' then 'whatsapp' when 'h' then 'threads' when 'e' then 'email'
                             when 'n' then 'share' when 'i' then 'instagram' when 'c' then 'copy' when 'd' then 'discord'
                             when 'p' then 'poster' else '' end;
begin
  if p_kind not in ('open', 'copy', 'text', 'whatsapp', 'threads', 'instagram', 'share', 'poster') then return; end if;
  if p_ref is null or not exists (select 1 from signups where ref = p_ref) then return; end if;
  perform throttle_check('event', 300, 50000);
  insert into events (kind, ref, src) values (p_kind, p_ref, case when p_kind = 'open' then v else '' end);
end $$;
