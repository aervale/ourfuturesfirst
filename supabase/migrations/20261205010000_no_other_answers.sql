-- The poll has no "Other" answer any more (David, 2026-12-05).
--
-- The site no longer offers it. The few who picked it lose that one answer: the question counts as unanswered for
-- them, and what they typed ("<question>_other") is deleted too. Their other answers and their sign-up stay; they can
-- answer again by editing their sign-up. A trigger strips "Other" from anything saved later as well, so a page
-- opened before this change can't bring it back.

create or replace function public.signups_no_other() returns trigger
language plpgsql set search_path = public as $$
begin
  if jsonb_typeof(new.answers) = 'object' then
    new.answers := coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(new.answers) e
                             where e.key !~ '_other$' and e.value <> '"Other"'::jsonb), '{}'::jsonb);
  end if;
  return new;
end $$;

drop trigger if exists signups_no_other on public.signups;
create trigger signups_no_other before insert or update of answers on public.signups
  for each row execute function public.signups_no_other();

-- the existing votes: setting answers fires the trigger above, which does the removing
update public.signups set answers = answers
  where exists (select 1 from jsonb_each(answers) e where e.key ~ '_other$' or e.value = '"Other"'::jsonb);
