-- 2026-12-15 David: no more "N new signatures in the last 24 hours!" recaps in Discord #signatures.
-- Stops the half-hourly `discord-recap` job (from signature_milestones), which was the only thing that queued them.
-- Milestone and first-signature posts come from the trigger on signatures, not this job, and carry on.
-- queue_recap(), sig_recaps and the bot's recap wording are left in place but nothing calls them.
select cron.unschedule('discord-recap')
where exists (select 1 from cron.job where jobname = 'discord-recap');
