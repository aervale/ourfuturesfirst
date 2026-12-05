-- Links copied for an Instagram story carry s=i (David, 2026-12-05), so an open from one is counted as from Instagram
-- on the admin page's Sharing tab. log_event is as before with 'i' added.

create or replace function public.log_event(p_kind text, p_ref text, p_src text default '') returns void
language plpgsql security definer set search_path = public as $$
declare v text := case p_src when 't' then 'text' when 'w' then 'whatsapp' when 'h' then 'threads' when 'e' then 'email'
                             when 'n' then 'share' when 'i' then 'instagram' else '' end;
begin
  if p_kind not in ('open', 'copy', 'text', 'whatsapp', 'threads', 'instagram', 'share') then return; end if;
  if p_ref is null or not exists (select 1 from signups where ref = p_ref) then return; end if;
  perform throttle_check('event', 300, 50000);
  insert into events (kind, ref, src) values (p_kind, p_ref, case when p_kind = 'open' then v else '' end);
end $$;
