-- "Statement" instead of "letter" in the emails the database sends (David, 2026-12-11).
-- Each function is re-created from its current definition with only the wording changed, so nothing else about it
-- (the layout, the security settings, the grants) moves. Running it again changes nothing.
--   deliver_support_code: "... list you with the faculty who endorse the statement."
--   launch_email:         subject "[STATEMENT RELEASE] Confirm your signature!", "Thanks for your interest in our
--                         statement!", "... helped shape the final statement."
--   send_test_link:       subject "Your answers for the student statement on AI"
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.deliver_support_code(text,text,text)'::regprocedure);
  n := replace(d, 'faculty who endorse the letter', 'faculty who endorse the statement');
  if n <> d then execute n; end if;

  d := pg_get_functiondef('public.launch_email(public.signups,uuid,text)'::regprocedure);
  n := replace(d, 'interest in our open letter!', 'interest in our statement!');
  n := replace(n, 'helped shape the final letter.', 'helped shape the final statement.');
  n := replace(n, '[LETTER RELEASE]', '[STATEMENT RELEASE]');
  if n <> d then execute n; end if;

  d := pg_get_functiondef('public.send_test_link(text,text,text,boolean)'::regprocedure);
  n := replace(d, 'for the student open letter on AI', 'for the student statement on AI');
  if n <> d then execute n; end if;
end $$;
