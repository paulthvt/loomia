-- Changing a step for one person or one event (#607, PR 3): rename,
-- postpone, skip. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000000a', 'a@example.com'), ('00000000-0000-0000-0000-00000000000c', 'c@example.com');
insert into public.workflow (id, owner_id, stage, name, repeats) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000000a', 'prospect', 'Samples', false);
insert into public.workflow_step (id, owner_id, workflow_id, position, label, days) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000f1', 1, 'Send the samples', 0),
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000f1', 2, 'Ask how they went', 3);
insert into public.person (id, owner_id, name, stage, workflow_id, at_position, last_tick) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', 'Anaïs', 'prospect', '00000000-0000-0000-0000-0000000000f1', 1, '2026-12-01'),
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a', 'Marie', 'prospect', '00000000-0000-0000-0000-0000000000f1', 2, '2026-12-01');
insert into public.event_workflow (id, owner_id, name, is_group) values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000a', 'Workshop', true);
insert into public.event_workflow_step (id, owner_id, event_workflow_id, label, days) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000c1', 'Remind the guests', -1);
insert into public.event (id, owner_id, title, starts_at, event_workflow_id) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a', 'Workshop 1', '2026-12-10 18:00+00', '00000000-0000-0000-0000-0000000000c1'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000000a', 'Workshop 2', '2026-12-17 18:00+00', '00000000-0000-0000-0000-0000000000c1'),
  ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-00000000000a', 'Workshop 3', '2026-12-24 18:00+00', '00000000-0000-0000-0000-0000000000c1');

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 1-2: renaming her step, and ticking it under that name.
update public.person set step_label = 'Send the lavender samples' where id = '00000000-0000-0000-0000-0000000000a1';
select public.complete_step('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1', '2026-12-02');
select is((select text from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1' and kind = 'step'),
  'Send the lavender samples', 'the history keeps the name she gave it');
-- 3: the next step shows its own label.
select is((select step_label from public.person where id = '00000000-0000-0000-0000-0000000000a1'), null,
  'the next step has no rename');

-- 4: postponing a step that isn't an event step.
select public.postpone_step('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b2', '2026-12-20');
select is((select public.due_on(p) from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2026-12-20'::date, 'any step can be postponed');
-- 5: postponing to today makes it due today.
select public.postpone_step('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b2', '2026-12-05');
select is((select public.due_on(p) from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2026-12-05'::date, 'postponed to today: due today');

-- 6-7: skipping her last step: done with it, no history.
select public.skip_step('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b2', '2026-12-05');
select is((select public.current_step_id(p) from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  null::uuid, 'skipping the last step finishes the workflow');
select is((select count(*)::int from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1' and kind = 'step'),
  1, 'a skip writes no history');
-- 8: skipping a step that isn't current is refused.
select throws_ok($$ select public.skip_step('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000b1', '2026-12-05') $$,
  'P0002', null, 'only the current step can be skipped');
-- 9: a rename is cleared when the step changes another way.
update public.person set step_label = 'Call her' where id = '00000000-0000-0000-0000-0000000000a2';
select public.skip_step('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000b2', '2026-12-05');
select is((select step_label from public.person where id = '00000000-0000-0000-0000-0000000000a2'), null,
  'moving on clears the rename');
-- 10: a blank rename is refused.
select throws_ok($$ update public.person set step_label = '  ' where id = '00000000-0000-0000-0000-0000000000a2' $$,
  '23514', null, 'a rename is not blank');

-- 11-12: a checklist step corrected for one event only.
insert into public.event_step_override (event_id, step_id, due_on, label, skipped) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d1', '2026-12-08', 'Text the guests', false),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000d1', null, null, true);
select results_eq(
  $$ select event_id, due_on, label, skipped from public.event_step_override order by event_id $$,
  $$ values ('00000000-0000-0000-0000-0000000000e1'::uuid, '2026-12-08'::date, 'Text the guests'::text, false),
            ('00000000-0000-0000-0000-0000000000e2'::uuid, null::date, null::text, true) $$,
  'each event keeps its own correction'
);
-- 12b: changing it again the way the app saves it (PostgREST upsert, #631).
insert into public.event_step_override (event_id, step_id, due_on, label, skipped) values
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000d1', '2026-12-15', null, false)
  on conflict (event_id, step_id) do update set event_id = excluded.event_id, step_id = excluded.step_id,
    due_on = excluded.due_on, label = excluded.label, skipped = excluded.skipped;
select is((select due_on from public.event_step_override where event_id = '00000000-0000-0000-0000-0000000000e2'),
  '2026-12-15'::date, 'the app''s upsert replaces a correction');
delete from public.event where id = '00000000-0000-0000-0000-0000000000e1';
select is((select count(*)::int from public.event_step_override where event_id = '00000000-0000-0000-0000-0000000000e1'), 0,
  'a correction goes with its event');

-- 13: a stranger sees none.
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
select is_empty($$ select 1 from public.event_step_override $$, 'owner-only');
-- 14: and can't write one for another account's event.
select throws_ok(
  $$ insert into public.event_step_override (event_id, step_id, skipped) values ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-0000000000d1', true) $$,
  '23503', null, 'no correction on someone else''s event');

-- 14: Undo of a tick after a rename brings her name back.
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
reset role;
insert into public.person (id, owner_id, name, stage, workflow_id, at_position, last_tick) values
  ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000000a', 'Léa', 'prospect', '00000000-0000-0000-0000-0000000000f1', 1, '2026-12-01');
set local role authenticated;
update public.person set step_label = 'Send the lavender ones' where id = '00000000-0000-0000-0000-0000000000a3';
select public.complete_step('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000b1', '2026-12-02');
select public.undo_step('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000b1', '2026-12-02', '2026-12-01',
  (select updated_at from public.person where id = '00000000-0000-0000-0000-0000000000a3'));
select is((select step_label from public.person where id = '00000000-0000-0000-0000-0000000000a3'),
  'Send the lavender ones', 'Undo brings her name for the step back');

-- 15: a one-step repeating workflow: the tick clears the rename.
reset role;
insert into public.workflow (id, owner_id, stage, name, repeats) values
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-00000000000a', 'team', 'Check-in', true);
insert into public.workflow_step (id, owner_id, workflow_id, position, label, days) values
  ('00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000f2', 1, 'Check in', 7);
insert into public.person (id, owner_id, name, stage, workflow_id, at_position, last_tick) values
  ('00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-00000000000a', 'Tom', 'team', '00000000-0000-0000-0000-0000000000f2', 1, '2026-12-01');
set local role authenticated;
update public.person set step_label = 'Call Tom' where id = '00000000-0000-0000-0000-0000000000a4';
select public.complete_step('00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-0000000000b3', '2026-12-08');
select is((select step_label from public.person where id = '00000000-0000-0000-0000-0000000000a4'), null,
  'the next round of a one-step workflow has no rename');

select * from finish();
rollback;
