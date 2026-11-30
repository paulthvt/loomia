-- Follow-ups (#574): a task linked to the event it follows up, and the
-- Mentorat template without "To do". Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com'),
  ('00000000-0000-0000-0000-00000000000c', 'c@example.com'),
  ('00000000-0000-0000-0000-00000000000d', 'd@example.com');

insert into public.event (id, owner_id, title, starts_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a',
   'Mentoring with Julie', '2026-11-30 15:00+00'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000000b',
   'Coffee', '2026-11-30 15:00+00');

set local role authenticated;
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 1: a task links to one of my events.
insert into public.task (title, due_on, event_id) values
  ('Send the guide',
   '2026-12-01', '00000000-0000-0000-0000-0000000000e1');
select results_eq(
  $$ select event_id from public.task where title = 'Send the guide' $$,
  $$ values ('00000000-0000-0000-0000-0000000000e1'::uuid) $$,
  'a task keeps the event it follows up'
);

-- 2: not to someone else's event.
select throws_ok(
  $$ insert into public.task (title, due_on, event_id) values
       ('Sneaky', '2026-12-01', '00000000-0000-0000-0000-0000000000e2') $$,
  '23503', null, 'a task cannot point at another user''s event'
);

-- 3: the link is set once, not moved.
select throws_ok(
  $$ update public.task set event_id = null where title = 'Send the guide' $$,
  '42501', null, 'event_id is not updatable'
);

-- 4: deleting the event keeps the task, unlinked.
delete from public.event where id = '00000000-0000-0000-0000-0000000000e1';
select results_eq(
  $$ select event_id from public.task where title = 'Send the guide' $$,
  $$ values (null::uuid) $$,
  'deleting the event keeps its follow-up as a plain task'
);

-- 5-6: new accounts' Mentorat has no "To do".
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
select public.seed_workflows('en', '2026-11-30');
select results_eq(
  $$ select report_fields from public.event_workflow where name = 'Mentoring' $$,
  $$ values (array['Topics covered', 'Actions done, in progress and planned',
       'Issues encountered', 'Other']) $$,
  'English Mentoring without To do'
);
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000d", "role": "authenticated"}';
select public.seed_workflows('fr', '2026-11-30');
select results_eq(
  $$ select report_fields from public.event_workflow where name = 'Mentorat' $$,
  $$ values (array['Sujets abordés', 'Actions faites / en cours et prévues',
       'Problématiques rencontrées', 'Divers']) $$,
  'French Mentorat without À faire'
);

select * from finish();
rollback;
