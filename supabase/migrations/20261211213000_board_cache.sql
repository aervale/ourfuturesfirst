-- The counts are worked out once and handed to everyone, not worked out again for every visitor (2026-12-11).
--
-- Why: board() reads every sign-up and builds 70 KB of JSON, about 50 ms of database work each time, and every open
-- page asks for it every 30 seconds (and recent_signups(), 25 ms, alongside). On 2026-12-11 at 3:15 PM ET a reminder
-- email went out; mail scanners opened the site hundreds of times at once (about 800 board() calls a minute), the
-- database had no processor time left, and for five minutes every request, signing included, waited 15 to 29 seconds.
-- The same thing happened on 2026-12-08.
--
-- Now: the answers of both functions are kept in one row (board_cache). board() and recent_signups() hand out that
-- copy. The copy is rebuilt when it is older than 5 seconds, or at once after any change to signups or signatures
-- (a trigger moves a counter on as the change is committed, which marks the copy old), so someone who has just signed
-- sees themselves counted straight away. Only one request rebuilds at a time; the others get the copy that is there.
-- What the two functions return is unchanged.
--
-- The queries themselves are unchanged and are now called board_build() and recent_build() (not callable from the
-- page). To change what the board holds, change board_build(); the page's BOARD_KEY rule still applies.

alter function public.board() rename to board_build;
alter function public.recent_signups() rename to recent_build;
revoke execute on function public.board_build() from public, anon, authenticated;
revoke execute on function public.recent_build() from public, anon, authenticated;

-- the counter: one row, moved on by every committed change to signups or signatures
create table public.board_mark (
  one boolean primary key default true check (one),
  n bigint not null default 1,
  tx bigint                                -- the transaction that moved it last, so one transaction moves it once
);
alter table public.board_mark enable row level security;
revoke all on public.board_mark from public, anon, authenticated;
insert into public.board_mark (one) values (true);

create table public.board_cache (
  one boolean primary key default true check (one),
  board jsonb,
  recent jsonb,
  gen bigint not null default 0,          -- board_mark.n when this copy was built
  at timestamptz not null default '-infinity'
);
alter table public.board_cache enable row level security; -- no policies: only the functions below read or write it
revoke all on public.board_cache from public, anon, authenticated;
insert into public.board_cache (one) values (true);

create function public.board_fresh() returns public.board_cache
language plpgsql volatile security definer set search_path = public as $$
declare c board_cache; g bigint;
begin
  select * into c from board_cache;
  select n into g from board_mark;
  if c.board is not null and c.gen = g and c.at > clock_timestamp() - interval '5 seconds' then return c; end if;
  -- old: one request rebuilds it. Anyone else arriving meanwhile takes the copy that is there if it is only old by
  -- the clock; if people or signatures have changed since it was built (or there is no copy yet), they wait for the
  -- rebuild, so that someone who has just signed is never shown the count without them.
  if not pg_try_advisory_xact_lock(74031151) then
    if c.board is not null and c.gen = g then return c; end if;
    perform pg_advisory_xact_lock(74031151);
  end if;
  select * into c from board_cache;
  select n into g from board_mark; -- read before the numbers, so a change that lands meanwhile still counts as newer
  if c.board is not null and c.gen = g and c.at > clock_timestamp() - interval '5 seconds' then return c; end if;
  update board_cache set board = board_build(), recent = recent_build(), gen = g, at = clock_timestamp() returning * into c;
  return c;
end $$;
revoke execute on function public.board_fresh() from public, anon, authenticated;

create function public.board() returns jsonb
language sql volatile security definer set search_path = public as $$
  select (board_fresh()).board;
$$;
create function public.recent_signups() returns jsonb
language sql volatile security definer set search_path = public as $$
  select (board_fresh()).recent;
$$;
revoke execute on function public.board() from public;
revoke execute on function public.recent_signups() from public;
grant execute on function public.board() to anon, authenticated, service_role;
grant execute on function public.recent_signups() to anon, authenticated, service_role;

-- Any change to the people or the signatures moves the counter on, so the next request rebuilds the copy. It runs
-- as the change is committed (a deferred trigger), so the counter's row is held only for that instant and a sign-up
-- never waits on it for longer; and because the counter moves in the same transaction, a rebuild can only see the
-- new number together with the change itself.
create function public.board_stale() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update board_mark set n = n + 1, tx = txid_current() where tx is distinct from txid_current();
  return null;
end $$;
revoke execute on function public.board_stale() from public, anon, authenticated;
create constraint trigger board_stale after insert or update or delete on public.signups
  deferrable initially deferred for each row execute function public.board_stale();
create constraint trigger board_stale after insert or update or delete on public.signatures
  deferrable initially deferred for each row execute function public.board_stale();
