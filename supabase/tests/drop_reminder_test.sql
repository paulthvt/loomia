-- The reminder table is gone (#607, PR 5): reminders became tasks in PR 2,
-- and its functions went with it. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

select hasnt_table('public', 'reminder', 'no reminder table');
select hasnt_function('public', 'complete_reminder', 'no complete_reminder');
select hasnt_function('public', 'skip_reminder', 'no skip_reminder');
select hasnt_function('public', 'undo_reminder', 'no undo_reminder');
select hasnt_function('public', 'undo_repeating_reminder', 'no undo_repeating_reminder');
select hasnt_function('public', 'reminder_next_on', 'no reminder_next_on');
select hasnt_function('public', 'log_with_reminder', 'no log_with_reminder');
select hasnt_function('public', 'copy_reminders_to_tasks', 'no copy_reminders_to_tasks');

select * from finish();
rollback;
