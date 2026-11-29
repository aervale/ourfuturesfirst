-- The Discord code email's small print, reworded (David, 2026-11-29). Only the two small-print lines change.

create or replace function public.discord_start(p_discord_id text, p_email text, p_intro text, p_lead boolean default null) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  e text := lower(trim(coalesce(p_email, ''))); i text := left(trim(coalesce(p_intro, '')), 1000); u jsonb; k text; code text;
begin
  if p_discord_id !~ '^[0-9]{5,25}$' then return jsonb_build_object('error', 'bad_request'); end if;
  if e !~ '^[^\s@]+@[^\s@]+$' or length(e) > 160 then return jsonb_build_object('error', 'bad_email'); end if;
  if char_length(i) < 20 then return jsonb_build_object('error', 'short_intro'); end if;
  u := lookup_uni(e);
  if u is null then return jsonb_build_object('error', 'not_university'); end if;
  -- organizers write at least 100 characters: those who chose "organizer" in Discord, or (no choice made, the old
  -- button) whose confirmed sign-up offered to organize
  if char_length(i) < 100 and (p_lead or (p_lead is null and exists (select 1 from signups x where x.email = e::citext and x.verified_at is not null and 'lead' = any(x.spread)))) then
    return jsonb_build_object('error', 'short_organizer_intro', 'have', char_length(i));
  end if;

  delete from discord_asks where at < now() - interval '1 day';
  if (select count(*) from discord_asks where discord_id = p_discord_id and at > now() - interval '1 hour') >= 5
     or (select count(*) from discord_asks where email = e and at > now() - interval '1 hour') >= 3
     or (select count(*) from discord_asks where at > now() - interval '1 hour') >= 600 then
    return jsonb_build_object('error', 'slow_down');
  end if;

  code := lpad((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint % 1000000)::text, 6, '0');
  insert into discord_asks (discord_id, email) values (p_discord_id, e);
  insert into discord_codes (discord_id, email, code_hash, intro, lead) values (p_discord_id, e, discord_code_hash(p_discord_id, code), i, p_lead)
    on conflict (discord_id) do update set email = excluded.email, code_hash = excluded.code_hash, intro = excluded.intro, lead = excluded.lead, tries = 0, created_at = now();

  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_api_key' limit 1;
  if k is null or k = '' then return jsonb_build_object('error', 'mail_off', 'uni', u->>'name'); end if;

  perform net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object(
      'from', 'Our Futures First <contact@ourfuturesfirst.org>',
      'reply_to', 'contact@ourfuturesfirst.org',
      'to', jsonb_build_array(e),
      'subject', code || ' is your Our Futures First Discord code',
      'text',
        'Your code for the Our Futures First Discord server: ' || code || E'\n\n' ||
        'Type it into Discord to join the chat for ' || (u->>'name') || '. It works for an hour.' || E'\n\n' ||
        'Someone typed this address in our Discord server. If this wasn''t you, you can safely ignore this email.',
      'html',
        '<p>Your code for the Our Futures First Discord server:</p>' ||
        '<p style="font-size:28px;font-weight:700;letter-spacing:4px">' || code || '</p>' ||
        '<p>Type it into Discord to join the chat for ' || html_escape(u->>'name') || '. It works for an hour.</p>' ||
        '<p style="color:#777;font-size:13px">Someone typed this address in our Discord server. If this wasn''t you, you can safely ignore this email.</p>')
  );
  return jsonb_build_object('ok', true, 'uni', u->>'name');
end $$;

revoke execute on function public.discord_start(text, text, text, boolean) from public, anon, authenticated;
grant execute on function public.discord_start(text, text, text, boolean) to service_role;
