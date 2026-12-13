-- 2026-12-13 David: the faculty code email says "Enter this code on the site to confirm this is your university
-- address. We'll then verify your details and publish your name alongside the faculty who endorse the statement
-- shortly." and its accent colour is the site's blue (#4A72C8) instead of red (#9E1A1A).
-- Rewrites deliver_support_code in place from its live definition (see shared-context: copy from live, not old files).
do $do$
declare d text := pg_get_functiondef('public.deliver_support_code(text,text,text)'::regprocedure); n text;
begin
  n := replace(d,
    $a$Type this code on the site to confirm this is your university address. We then check your details, and list you with the faculty who endorse the statement.$a$,
    $a$Enter this code on the site to confirm this is your university address. We''ll then verify your details and publish your name alongside the faculty who endorse the statement shortly.$a$);
  if n = d then raise exception 'html wording not found'; end if; d := n;
  n := replace(d,
    $a$Type it on ourfuturesfirst.org to confirm this is your university address. We then check your details, and list you with the faculty who endorse the statement. It works for 24 hours.$a$,
    $a$Enter it on ourfuturesfirst.org to confirm this is your university address. We''ll then verify your details and publish your name alongside the faculty who endorse the statement shortly. It works for 24 hours.$a$);
  if n = d then raise exception 'text wording not found'; end if; d := n;
  n := replace(d, '#9E1A1A', '#4A72C8');
  if n = d then raise exception 'accent colour not found'; end if;
  execute n;
end $do$;
