-- Drop the reminder table (#607, PR 5). Breaking, on purpose: reminders
-- became tasks in 20261205082538_task_person.sql (v2026.12.2), and no build
-- since reads or writes them. Merged once both phones run v2026.12.2 or later.
-- History entries of kind 'reminder' stay: ticking a task about someone
-- still writes them.

drop function public.copy_reminders_to_tasks();
drop function public.log_with_reminder(
  uuid, public.activity_kind, text, date, numeric, text, date);
drop function public.complete_reminder(uuid, date);
drop function public.skip_reminder(uuid, date);
drop function public.undo_reminder(
  uuid, uuid, text, date, timestamptz, date, timestamptz);
drop function public.undo_repeating_reminder(
  uuid, uuid, text, date, timestamptz, integer, text, date, date, date, date,
  timestamptz);
drop function public.reminder_next_on(public.reminder, date);
-- Its trigger, index and policies go with it.
drop table public.reminder;
