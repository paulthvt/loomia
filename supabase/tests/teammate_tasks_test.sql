-- Tasks for a connected teammate (#574): A leads, B is A's contact P and
-- gets tasks, C is a stranger. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com', '{"first_name": "Anna"}'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com', '{"first_name": "Marie"}'),
  ('00000000-0000-0000-0000-00000000000c', 'c@example.com', '{"first_name": "Chris"}');
insert into public.person (id, owner_id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', 'Marie Martin', 'team');
insert into public.event (id, owner_id, title, starts_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a', 'Mentoring Marie', now()),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000000a', 'Coffee', now());
insert into public.person (id, owner_id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a', 'Paul', 'team');
insert into public.event_attendee (event_id, person_id, owner_id) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a');
insert into public.share_link (mentor_id, member_id, person_id, items) values
  ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000a1', '{goals,tasks}');

create function pg_temp.send(p_event uuid, p_title text default 'Pick her kit')
returns void language sql as $$
  select public.send_follow_up(p_event, '00000000-0000-0000-0000-0000000000a1', p_title, '2026-12-05')
$$;
grant execute on function pg_temp.send(uuid, text) to authenticated;

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 1: A sends.
select lives_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1') $$, 'the lead sends a follow-up');
select results_eq(
  $$ select event_id, title, due_on, name from public.sent_follow_up $$,
  $$ values ('00000000-0000-0000-0000-0000000000e1'::uuid, 'Pick her kit'::text, '2026-12-05'::date, 'Marie'::text) $$,
  'the lead keeps a record of what was sent'
);

-- 2: the lead still reads none of the member's tasks.
select is_empty($$ select 1 from public.task $$, 'the lead reads none of the member''s tasks');

-- 3-7: every refusal is the same.
reset role;
update public.share_link set items = '{goals}';
set local role authenticated;
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1') $$, 'P0001', 'cannot_send', 'tasks off');
reset role;
update public.share_link set items = '{goals,tasks}';
update public.person set stage = 'customer' where id = '00000000-0000-0000-0000-0000000000a1';
set local role authenticated;
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1') $$, 'P0001', 'cannot_send', 'off the team');
reset role;
update public.person set stage = 'team' where id = '00000000-0000-0000-0000-0000000000a1';
set local role authenticated;
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e2') $$, 'P0001', 'cannot_send', 'not an attendee');
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1', '  ') $$, 'P0001', 'cannot_send', 'blank title');
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1') $$, 'P0001', 'cannot_send', 'a stranger');

-- An attendee on the team but not connected.
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
select throws_ok(
  $$ select public.send_follow_up('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000a2', 'x', '2026-12-05') $$,
  'P0001', 'cannot_send', 'not connected'
);
-- The connection stopped before sending.
reset role;
create temp table kept_link as select * from public.share_link;
delete from public.share_link;
set local role authenticated;
select throws_ok($$ select pg_temp.send('00000000-0000-0000-0000-0000000000e1') $$, 'P0001', 'cannot_send', 'connection stopped');
reset role;
insert into public.share_link select * from kept_link;
set local role authenticated;
-- No refusal left a record: only the first send.
select is(
  (select count(*)::int from public.sent_follow_up), 1,
  'refusals record nothing'
);

-- 10: no direct writes to the record.
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
select throws_ok(
  $$ insert into public.sent_follow_up (event_id, title, due_on, name)
     values ('00000000-0000-0000-0000-0000000000e1', 'x', '2026-12-05', 'x') $$,
  '42501', null, 'the record is written by sending only'
);

-- 8: removing the record leaves her task.
delete from public.sent_follow_up;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
select results_eq(
  $$ select title, from_name, event_id from public.task $$,
  $$ values ('Pick her kit'::text, 'Anna'::text, null::uuid) $$,
  'the member has the task, from Anna, linked to nothing of hers'
);

-- 9: she can't rewrite who it is from.
select throws_ok(
  $$ update public.task set from_name = 'Someone' $$,
  '42501', null, 'from_name is not updatable'
);

-- 11: a lead without a first name: no From.
reset role;
update auth.users set raw_user_meta_data = '{}' where id = '00000000-0000-0000-0000-00000000000a';
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
select pg_temp.send('00000000-0000-0000-0000-0000000000e1', 'Second');
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
select is(
  (select from_name from public.task where title = 'Second'),
  null, 'no first name, no From'
);

select * from finish();
rollback;
