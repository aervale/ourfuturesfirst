-- No automatic thank-you email to faculty after approval (April, 2026-12-14). Removes the hourly job; the functions stay
-- (unused) so it can be turned back on by re-scheduling 'faculty-thanks'. support_thanks was empty when this ran: none sent.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from cron.job where jobname = 'faculty-thanks') then
    perform cron.unschedule('faculty-thanks');
  end if;
end $$;
