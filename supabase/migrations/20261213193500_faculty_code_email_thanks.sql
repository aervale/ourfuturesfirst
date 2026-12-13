-- 2026-12-13 David: the faculty code email says "Enter this code on the site to confirm your university address.
-- We'll manually verify your details and publish your name shortly. Thank you."
-- Rewrites deliver_support_code in place from its live definition (see shared-context: copy from live, not old files).
do $do$
declare d text := pg_get_functiondef('public.deliver_support_code(text,text,text)'::regprocedure); n text;
begin
  n := replace(d,
    $a$Enter this code on the site to confirm this is your university address. We''ll then verify your details and publish your name alongside the faculty who endorse the statement shortly.$a$,
    $a$Enter this code on the site to confirm your university address. We''ll manually verify your details and publish your name shortly. Thank you.$a$);
  if n = d then raise exception 'html wording not found'; end if; d := n;
  n := replace(d,
    $a$Enter it on ourfuturesfirst.org to confirm this is your university address. We''ll then verify your details and publish your name alongside the faculty who endorse the statement shortly. It works for 24 hours.$a$,
    $a$Enter it on ourfuturesfirst.org to confirm your university address. We''ll manually verify your details and publish your name shortly. Thank you. It works for 24 hours.$a$);
  if n = d then raise exception 'text wording not found'; end if;
  execute n;
end $do$;
