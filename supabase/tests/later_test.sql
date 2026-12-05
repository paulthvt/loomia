-- Later on what the app works out (#607, PR 4): an LRP renewal, an
-- invitation follow-up, what's next. Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000000a', 'a@example.com'), ('00000000-0000-0000-0000-00000000000c', 'c@example.com');
insert into public.person (id, owner_id, name, stage, loyalty_since, loyalty_day) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', 'Anna', 'customer', '2026-01-01', 15);
insert into public.event (id, owner_id, title, starts_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a', 'Workshop', '2026-12-20 18:00+00');
insert into public.person (id, owner_id, name, stage) values ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a', 'Marie', 'prospect');
insert into public.event_attendee (event_id, person_id, owner_id, going, invited_on) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-00000000000a', false, '2026-12-01');

set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 1: the renewal asks from 3 days before.
select is((select public.loyalty_renewal_on(p, '2026-12-12') from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2026-12-15'::date, 'asked 3 days before');
-- 2: later until the 14th: hidden on the 13th, back on the 14th.
update public.person set loyalty_later_until = '2026-12-14' where id = '00000000-0000-0000-0000-0000000000a1';
select is((select public.loyalty_renewal_on(p, '2026-12-13') from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  null::date, 'hidden until the day picked');
select is((select public.loyalty_renewal_on(p, '2026-12-14') from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2026-12-15'::date, 'back on the day picked');
-- 4: past its own day: gone this month, next month asks again.
update public.person set loyalty_later_until = '2026-12-16' where id = '00000000-0000-0000-0000-0000000000a1';
select is((select public.loyalty_renewal_on(p, '2027-01-12') from public.person p where id = '00000000-0000-0000-0000-0000000000a1'),
  '2027-01-15'::date, 'next month asks as usual');
-- 5: checking it clears the later.
update public.person set loyalty_later_until = '2026-12-14' where id = '00000000-0000-0000-0000-0000000000a1';
select public.check_loyalty('00000000-0000-0000-0000-0000000000a1', '2026-12-15', '2026-12-14', 'LRP renews');
select is((select loyalty_later_until from public.person where id = '00000000-0000-0000-0000-0000000000a1'), null::date,
  'checking clears the later');

-- 6-7: a follow-up waits until the day picked, then counts from a real one.
select is((select public.follow_up_on(a) from public.event_attendee a where person_id = '00000000-0000-0000-0000-0000000000a2'),
  '2026-12-04'::date, 'three days after the invite');
update public.event_attendee set follow_up_later = '2026-12-10' where person_id = '00000000-0000-0000-0000-0000000000a2';
select is((select public.follow_up_on(a) from public.event_attendee a where person_id = '00000000-0000-0000-0000-0000000000a2'),
  '2026-12-10'::date, 'later wins while later');
update public.event_attendee set followed_up_on = '2026-12-09' where person_id = '00000000-0000-0000-0000-0000000000a2';
select is((select public.follow_up_on(a) from public.event_attendee a where person_id = '00000000-0000-0000-0000-0000000000a2'),
  '2026-12-12'::date, 'a real follow-up counts again');

-- 9-10: what's next waits too, in the summary count (owner C has only Léa).
reset role;
insert into public.workflow (id, owner_id, stage, name, repeats) values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000000c', 'customer', 'New customer', false);
insert into public.workflow_step (id, owner_id, workflow_id, position, label, days) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-0000000000f1', 1, 'Welcome', 0);
insert into public.person (id, owner_id, name, stage, workflow_id, at_position, last_tick, next_later_until) values
  ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-00000000000c', 'Léa', 'customer', '00000000-0000-0000-0000-0000000000f1', 1e9, '2026-12-01', '2026-12-20');
select is(public.due_people_count('00000000-0000-0000-0000-00000000000c', '2026-12-19'), 0, 'what''s next hidden until the day picked');
select is(public.due_people_count('00000000-0000-0000-0000-00000000000c', '2026-12-20'), 1, 'what''s next counts again on the day picked');

-- 11: someone else can't postpone your renewal.
set local role authenticated;
set local request.jwt.claims = '{"sub": "00000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
update public.person set loyalty_later_until = '2027-06-01' where id = '00000000-0000-0000-0000-0000000000a1';
reset role;
select is((select loyalty_later_until from public.person where id = '00000000-0000-0000-0000-0000000000a1'), null::date,
  'owner-only');

-- 12: what's next put off, then a new workflow: the later goes with it.
update public.person set at_position = 1 where id = '00000000-0000-0000-0000-0000000000a3';
select is((select next_later_until from public.person where id = '00000000-0000-0000-0000-0000000000a3'), null::date,
  'a new place clears the later');

select * from finish();
rollback;
