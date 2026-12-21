-- check_person_date_row and undo_check_person_date_row (#677): they return
-- the date as the write left it. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com');

set local role authenticated;
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

insert into public.person (id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a1', 'Julie', 'customer');
-- Older updated_at than now(), so "fresh" can be told apart. As the owner
-- of the table: the app can't write updated_at.
reset role;
insert into public.person_date
  (id, owner_id, person_id, kind, month, day, remind_ahead, later_until, updated_at)
  values
  ('00000000-0000-0000-0000-00000000d001', '00000000-0000-0000-0000-00000000000a',
   '00000000-0000-0000-0000-0000000000a1', 'birthday', 3, 12, 3, '2027-03-11',
   now() - interval '1 day');
set local role authenticated;

create temp table checked as
  select * from public.check_person_date_row(
    '00000000-0000-0000-0000-00000000d001', '2027-03-12', '2027-03-10', 'Birthday'
  );

select is(checked_for, '2027-03-12'::date, 'check returns checked_for = occurrence')
  from checked;
select is(later_until, null::date, 'check returns later_until cleared')
  from checked;
select is(updated_at, now(), 'check returns a fresh updated_at')
  from checked;

create temp table undone as
  select * from public.undo_check_person_date_row(
    '00000000-0000-0000-0000-00000000d001', '2027-03-12', null, '2027-03-11',
    (select updated_at from checked)
  );

select is(checked_for, null::date, 'undo returns checked_for restored')
  from undone;
select is(later_until, '2027-03-11'::date, 'undo returns later_until restored')
  from undone;

-- Another owner's date: both refuse, as the old functions do.
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';

select throws_ok(
  $q$select public.check_person_date_row(
    '00000000-0000-0000-0000-00000000d001', '2027-03-12', '2027-03-12', 'x')$q$,
  'P0002', null, 'another user: check refused'
);
select throws_ok(
  $q$select public.undo_check_person_date_row(
    '00000000-0000-0000-0000-00000000d001', '2027-03-12', null, null, now())$q$,
  'P0002', null, 'another user: undo refused'
);

reset role;
select is(
  (select checked_for from public.person_date
    where id = '00000000-0000-0000-0000-00000000d001'),
  null::date,
  'another user: the date is untouched'
);

select ok(
  not has_function_privilege('anon',
    'public.check_person_date_row(uuid, date, date, text)', 'execute'),
  'anon cannot execute check_person_date_row'
);
select ok(
  not has_function_privilege('anon',
    'public.undo_check_person_date_row(uuid, date, date, date, timestamptz)', 'execute'),
  'anon cannot execute undo_check_person_date_row'
);

select * from finish();
rollback;
