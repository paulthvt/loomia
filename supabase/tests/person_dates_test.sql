-- Person dates (#670): birthdays and custom dates, with reminders, checking,
-- and later. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(38);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com');

set local role authenticated;
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

insert into public.person (id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a1', 'Julie', 'customer'),
  ('00000000-0000-0000-0000-0000000000a2', 'Claire', 'customer');

-- User b's person for cross-owner tests
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
insert into public.person (id, name, stage) values
  ('00000000-0000-0000-0000-0000000000b1', 'Marie', 'customer');
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 12 Mar, ahead 3: due from 9th to 12th
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d001', '00000000-0000-0000-0000-0000000000a1',
   'birthday', 3, 12, 3);

select is(
  public.person_date_on(d, '2027-03-08'::date),
  null::date,
  '12 Mar ahead 3: null on 2027-03-08'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-09'::date),
  '2027-03-12'::date,
  '12 Mar ahead 3: due on 2027-03-09'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-12'::date),
  '2027-03-12'::date,
  '12 Mar ahead 3: due on 2027-03-12'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-13'::date),
  null::date,
  '12 Mar ahead 3: null on 2027-03-13'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- ahead 0: due only on the day
update public.person_date set remind_ahead = 0
  where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-11'::date),
  null::date,
  '12 Mar ahead 0: null on 2027-03-11'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-12'::date),
  '2027-03-12'::date,
  '12 Mar ahead 0: due on 2027-03-12'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- ahead null: null on the day
update public.person_date set remind_ahead = null
  where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-12'::date),
  null::date,
  '12 Mar ahead null: null on 2027-03-12'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- rollover: 2 Jan, ahead 7, on 2026-12-26 → 2027-01-02
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d002', '00000000-0000-0000-0000-0000000000a1',
   'birthday', 1, 2, 7);

select is(
  public.person_date_on(d, '2026-12-26'::date),
  '2027-01-02'::date,
  'rollover: 2 Jan ahead 7 due on 2026-12-26'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d002';

-- Done for 2 Jan 2027: hidden on 2027-01-01, next year's from 2027-12-26
update public.person_date set checked_for = '2027-01-02'
  where id = '00000000-0000-0000-0000-00000000d002';

select is(
  public.person_date_on(d, '2027-01-01'::date),
  null::date,
  'Done for 2 Jan ahead 7: hidden on 2027-01-01'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d002';

select is(
  public.person_date_on(d, '2027-12-26'::date),
  '2028-01-02'::date,
  'Done for 2 Jan ahead 7: next year due on 2027-12-26'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d002';

-- 30 Dec seen in early January: not due, never late
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d008', '00000000-0000-0000-0000-0000000000a1',
   'birthday', 12, 30, 7);

select is(
  public.person_date_on(d, '2027-01-02'::date),
  null::date,
  '30 Dec ahead 7: not due on 2027-01-02'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d008';

-- 29 Feb, ahead 0: on 2027-02-28 → 2027-02-28; on 2028-02-29 → 2028-02-29
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d003', '00000000-0000-0000-0000-0000000000a1',
   'birthday', 2, 29, 0);

select is(
  public.person_date_on(d, '2027-02-28'::date),
  '2027-02-28'::date,
  '29 Feb ahead 0: clamped to 2027-02-28'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d003';

select is(
  public.person_date_on(d, '2028-02-29'::date),
  '2028-02-29'::date,
  '29 Feb ahead 0: actual on 2028-02-29'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d003';

-- checked: after check_person_date for 2027-03-12, null on 2027-03-10; next year due on 2028-03-09
update public.person_date set remind_ahead = 3
  where id = '00000000-0000-0000-0000-00000000d001';

select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-12'::date,
  'Birthday reminder'
);

select is(
  public.person_date_on(d, '2027-03-10'::date),
  null::date,
  'checked: null on 2027-03-10 after check'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2028-03-09'::date),
  '2028-03-12'::date,
  'checked: next year due on 2028-03-09'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- later: later_until = 2027-03-11 → null on 2027-03-10, due on 2027-03-11
update public.person_date
  set checked_for = null, later_until = '2027-03-11'::date
  where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-10'::date),
  null::date,
  'later: null on 2027-03-10 when later_until = 2027-03-11'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  public.person_date_on(d, '2027-03-11'::date),
  '2027-03-12'::date,
  'later: due on 2027-03-11 when later_until = 2027-03-11'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- Done clears later
select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-11'::date,
  'Birthday reminder'
);

select is(
  d.later_until,
  null::date,
  'Done clears later_until'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- update clears later: change day → later_until is null
update public.person_date set later_until = '2027-03-15'::date
  where id = '00000000-0000-0000-0000-00000000d001';
update public.person_date set day = 13
  where id = '00000000-0000-0000-0000-00000000d001';

select is(
  d.later_until,
  null::date,
  'update clears later: changing day clears later_until'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- update clears later: change month → later_until is null
update public.person_date set later_until = '2027-04-15'::date, day = 12
  where id = '00000000-0000-0000-0000-00000000d001';
update public.person_date set month = 4
  where id = '00000000-0000-0000-0000-00000000d001';

select is(
  d.later_until,
  null::date,
  'update clears later: changing month clears later_until'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- check twice: one reminder activity
delete from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1';
update public.person_date set month = 3, checked_for = null, later_until = null
  where id = '00000000-0000-0000-0000-00000000d001';

select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-12'::date,
  'First check'
);

select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-12'::date,
  'Second check'
);

select is(
  count(*)::int,
  1,
  'check twice: one reminder activity'
) from public.activity
  where person_id = '00000000-0000-0000-0000-0000000000a1'
    and kind = 'reminder';

-- undo restores checked_for and removes the entry
select public.undo_check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  null::date,
  null::date,
  d.updated_at
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  d.checked_for,
  null::date,
  'undo: restores checked_for to null'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  count(*)::int,
  0,
  'undo: removes the reminder activity'
) from public.activity
  where person_id = '00000000-0000-0000-0000-0000000000a1'
    and kind = 'reminder';

-- undo refused with a stale updated_at. now() is constant in a transaction,
-- so an edit here can't move updated_at: the test passes an older one, as an
-- edit since the check would leave it.
select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-12'::date,
  'Check before update'
);

select throws_ok(
  format('select public.undo_check_person_date(%L, %L, %L, %L, %L)',
    '00000000-0000-0000-0000-00000000d001',
    '2027-03-12'::date,
    null::date,
    null::date, (select updated_at from public.person_date where id = '00000000-0000-0000-0000-00000000d001') - interval '1 second'),
  'P0002',
  null,
  'undo refused with a stale updated_at'
);

-- undo refused when the date is gone
delete from public.person_date where id = '00000000-0000-0000-0000-00000000d001';

select throws_ok(
  format('select public.undo_check_person_date(%L, %L, %L, %L, %L)',
    '00000000-0000-0000-0000-00000000d001',
    '2027-03-12'::date,
    null::date,
    null::date,
    now()
  ),
  'P0002',
  null,
  'undo refused when the date is gone'
);

-- another owner: can't select/insert/update the date, check_person_date raises
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';

insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d004', '00000000-0000-0000-0000-0000000000b1',
   'birthday', 5, 20, 3);

set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

select is(
  count(*)::int,
  0,
  'another owner: cannot select other user dates'
) from public.person_date where person_id = '00000000-0000-0000-0000-0000000000b1';

select throws_ok(
  format('insert into public.person_date (person_id, kind, month, day) values (%L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000b1',
    'birthday',
    6,
    15
  ),
  '23503',
  null,
  'another owner: cannot insert date for other user person'
);

select throws_ok(
  format('select public.check_person_date(%L, %L, %L, %L)',
    '00000000-0000-0000-0000-00000000d004',
    '2027-05-20'::date,
    '2027-05-20'::date,
    'Attempt'
  ),
  'P0002',
  null,
  'another owner: check_person_date raises for other user date'
);

select throws_ok(
  format('select public.undo_check_person_date(%L, %L, %L, %L, %L)',
    '00000000-0000-0000-0000-00000000d004',
    '2027-05-20'::date,
    null::date,
    null::date,
    now()
  ),
  'P0002',
  null,
  'another owner: undo_check_person_date raises for other user date'
);

-- constraints: custom without label, birthday with label, 30 Feb, remind_ahead = 5
select throws_ok(
  format('insert into public.person_date (person_id, kind, month, day) values (%L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000a1',
    'custom',
    7,
    10
  ),
  '23514',
  null,
  'constraint: custom without label rejected'
);

select throws_ok(
  format('insert into public.person_date (person_id, kind, label, month, day) values (%L, %L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000a1',
    'birthday',
    'Anniversary',
    8,
    20
  ),
  '23514',
  null,
  'constraint: birthday with label rejected'
);

select throws_ok(
  format('insert into public.person_date (person_id, kind, month, day) values (%L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000a1',
    'birthday',
    2,
    30
  ),
  '23514',
  null,
  'constraint: 30 Feb rejected'
);

select throws_ok(
  format('insert into public.person_date (person_id, kind, month, day) values (%L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000a1',
    'birthday',
    4,
    31
  ),
  '23514',
  null,
  'constraint: 31 April rejected'
);

select throws_ok(
  format('insert into public.person_date (person_id, kind, month, day, remind_ahead) values (%L, %L, %L, %L, %L)',
    '00000000-0000-0000-0000-0000000000a1',
    'birthday',
    9,
    15,
    5
  ),
  '23514',
  null,
  'constraint: remind_ahead = 5 rejected'
);

-- due_people_count counts a person whose only due item is a date, once
delete from public.person_date;
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d005', '00000000-0000-0000-0000-0000000000a2',
   'birthday', 3, 15, 3);

select is(
  public.due_people_count((select auth.uid()), '2027-03-13'::date),
  1,
  'due_people_count: counts person with due date'
);


-- undo restores later_until
delete from public.activity where person_id = '00000000-0000-0000-0000-0000000000a1';
-- Recreate d001 since it was deleted earlier
insert into public.person_date (id, person_id, kind, month, day, remind_ahead, later_until) values
  ('00000000-0000-0000-0000-00000000d001', '00000000-0000-0000-0000-0000000000a1',
   'birthday', 3, 12, 3, '2027-03-15'::date);

select public.check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  '2027-03-12'::date,
  'Check with later'
);

select public.undo_check_person_date(
  '00000000-0000-0000-0000-00000000d001',
  '2027-03-12'::date,
  null::date,
  '2027-03-15'::date,
  d.updated_at
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

select is(
  d.later_until,
  '2027-03-15'::date,
  'undo: restores later_until'
) from public.person_date d where id = '00000000-0000-0000-0000-00000000d001';

-- other owner: cannot update (user a tries to update user b's date)
update public.person_date set month = 6
  where id = '00000000-0000-0000-0000-00000000d004';

-- User b can still see their own date unchanged
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';

select is(
  (select month from public.person_date where id = '00000000-0000-0000-0000-00000000d004'),
  5::smallint,
  'other owner: user a cannot update user b date (RLS: 0 rows affected)'
);

set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- due_people_count counts once: person with two due dates
delete from public.person_date;
insert into public.person_date (id, person_id, kind, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d006', '00000000-0000-0000-0000-0000000000a2',
   'birthday', 3, 15, 3);
insert into public.person_date (id, person_id, kind, label, month, day, remind_ahead) values
  ('00000000-0000-0000-0000-00000000d007', '00000000-0000-0000-0000-0000000000a2',
   'custom', 'Anniversary', 3, 20, 7);

select is(
  public.due_people_count((select auth.uid()), '2027-03-13'::date),
  1,
  'due_people_count: counts person once with two due dates'
);

select * from finish();
rollback;
