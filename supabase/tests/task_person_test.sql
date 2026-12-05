-- A task about a contact (#607, PR 2): its tick goes in their history,
-- its repeats keep them, reminders became tasks. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000000a', 'a@example.com');
insert into public.person (id, owner_id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', 'Cécile', 'team'),
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a', 'Marie', 'customer');
insert into public.event (id, owner_id, title, starts_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a', 'Mentoring Cécile', now()),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000000a', 'Workshop', now());
insert into public.event_attendee (event_id, person_id, owner_id) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a'), ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a');
-- Written before PR 2: a reminder, and follow-ups with no person.
insert into public.reminder (id, owner_id, person_id, text, due_on) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'Call back about the kit', '2026-12-10');
insert into public.task (id, owner_id, title, due_on, event_id) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000000a', 'Send the guide', '2026-12-06', '00000000-0000-0000-0000-0000000000e1'),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000000a', 'Book the room', '2026-12-06', '00000000-0000-0000-0000-0000000000e2');
select public.copy_reminders_to_tasks();
select public.copy_reminders_to_tasks();

-- 1: reminders became tasks, once.
select results_eq(
  $$ select person_id, due_on from public.task where title = 'Call back about the kit' $$,
  $$ values ('00000000-0000-0000-0000-0000000000a2'::uuid, '2026-12-10'::date) $$,
  'a reminder became one task about its person'
);
-- 2-3: follow-ups of a one-person event are about that person.
select is((select person_id from public.task where id = '00000000-0000-0000-0000-0000000000f1'), '00000000-0000-0000-0000-0000000000a1'::uuid,
  'a follow-up of a one-person event is about its attendee');
select is((select person_id from public.task where id = '00000000-0000-0000-0000-0000000000f2'), null::uuid,
  'a group event''s follow-up stays about no one');

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 4: ticking writes their history.
update public.task set done_on = '2026-12-06' where id = '00000000-0000-0000-0000-0000000000f1';
select results_eq(
  $$ select kind::text, text, happened_on, task_id from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1' $$,
  $$ values ('reminder', 'Send the guide', '2026-12-06'::date, '00000000-0000-0000-0000-0000000000f1'::uuid) $$,
  'ticking a task about her writes her history'
);
-- 5: it counts as contact.
select is((select public.last_contact_on(p) from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2026-12-06'::date, 'the tick is a contact');
-- 6: unticking removes exactly that entry.
insert into public.activity (person_id, kind, text, happened_on) values
  ('00000000-0000-0000-0000-0000000000a1', 'reminder', 'Send the guide', '2026-12-06');
update public.task set done_on = null where id = '00000000-0000-0000-0000-0000000000f1';
select is((select count(*)::int from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1'), 1,
  'unticking removes the entry it wrote, not an older one');
-- 7: a task about no one writes nothing.
insert into public.task (title, due_on) values ('Order flyers', '2026-12-06');
update public.task set done_on = '2026-12-06' where title = 'Order flyers';
select is((select count(*)::int from public.activity where text = 'Order flyers'), 0,
  'a task about no one writes no history');

-- 8-9: a repeating one keeps its person and event.
insert into public.task (id, title, due_on, person_id, event_id, repeat_every, repeat_unit, repeat_from, scheduled_on)
  values ('00000000-0000-0000-0000-0000000000c1', 'Weekly check', '2026-12-06', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000e1', 1, 'week', '2026-12-06', '2026-12-06');
select public.complete_task('00000000-0000-0000-0000-0000000000c1', '2026-12-06');
select results_eq(
  $$ select person_id, event_id from public.task where follows_id = '00000000-0000-0000-0000-0000000000c1' $$,
  $$ values ('00000000-0000-0000-0000-0000000000a1'::uuid, '00000000-0000-0000-0000-0000000000e1'::uuid) $$,
  'the next one keeps its person and event'
);
select is((select count(*)::int from public.activity where text = 'Weekly check'), 1,
  'one entry per tick');

-- 10-11: counts for the daily summary.
reset role;
insert into public.task (owner_id, title, due_on, person_id) values
  ('00000000-0000-0000-0000-00000000000a', 'Due today', current_date, '00000000-0000-0000-0000-0000000000a2'),
  ('00000000-0000-0000-0000-00000000000a', 'Tomorrow', current_date + 1, '00000000-0000-0000-0000-0000000000a2');
select ok(public.due_people_count('00000000-0000-0000-0000-00000000000a', current_date) >= 1,
  'a task about her due today makes her due');
select is(
  (select count(*)::int from public.task t
    where t.owner_id = '00000000-0000-0000-0000-00000000000a' and t.done_on is null and t.due_on <= current_date
      and t.person_id is null),
  public.due_tasks_count('00000000-0000-0000-0000-00000000000a', current_date),
  'tasks counted are about no one');

-- 12: deleting her deletes her tasks.
delete from public.person where id = '00000000-0000-0000-0000-0000000000a2';
select is((select count(*)::int from public.task where person_id = '00000000-0000-0000-0000-0000000000a2'), 0,
  'her tasks go with her');

-- 13: migration-only.
select ok(not has_function_privilege('authenticated', 'public.copy_reminders_to_tasks()', 'execute'),
  'the copy is migration-only');

select * from finish();
rollback;
