-- 2026-12-13 David: the faculty code email ends "If you didn't ask for this code, you can safely ignore this email."
-- (was "ask for this"), in both the plain-text and the HTML part.
-- Rewrites deliver_support_code in place from its live definition (see shared-context: copy from live, not old files).
do $do$
declare d text := pg_get_functiondef('public.deliver_support_code(text,text,text)'::regprocedure); n text;
begin
  n := replace(d, $a$If you didn''t ask for this, you can safely ignore this email.$a$,
                  $a$If you didn''t ask for this code, you can safely ignore this email.$a$);
  if n = d then raise exception 'last line not found'; end if;
  execute n;
end $do$;
