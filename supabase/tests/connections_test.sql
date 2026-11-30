-- Connections (#574): goals are one thing a connection shares, tasks
-- another. A connects with B, B shares what items say. Run with
-- `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com', '{"first_name": "Anna"}'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com', '{"first_name": "Marie"}');
insert into public.person (id, owner_id, name, stage) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a',
   'Marie', 'team');
insert into public.month_plan (owner_id, month, own_volume_target,
  level_target, prospects_target)
  values ('00000000-0000-0000-0000-00000000000b',
          date_trunc('month', now() at time zone 'utc'), 500, 'Gold', 4),
         ('00000000-0000-0000-0000-00000000000b',
          date_trunc('month', now() at time zone 'utc') - interval '1 month',
          null, null, null);
update public.month_plan set level_actual = 'Silver', closed_at = now()
  where owner_id = '00000000-0000-0000-0000-00000000000b'
    and month < date_trunc('month', now() at time zone 'utc');
insert into public.about_me (owner_id, why) values
  ('00000000-0000-0000-0000-00000000000b', 'My kids');
-- 5: a link made without items gets the default.
insert into public.share_link (mentor_id, member_id, person_id) values
  ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000b',
   '00000000-0000-0000-0000-0000000000a1');
select is(
  (select items from public.share_link),
  '{goals,activity_targets}'::public.share_item[],
  'a new link shares goals and activity targets'
);

create function pg_temp.goals() returns table (
  items public.share_item[], plan jsonb, level_now text, progress jsonb,
  why text
) language sql as $$
  select g.items, g.plan, g.level_now, g.progress, g.why
  from (select date_trunc('month', now() at time zone 'utc') as m) b,
    public.shared_goals('00000000-0000-0000-0000-0000000000a1', b.m::date,
      b.m at time zone 'utc', (b.m + interval '1 month') at time zone 'utc') g
$$;
grant execute on function pg_temp.goals() to authenticated;

set local role authenticated;
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';

-- 1: goals shared.
select results_eq(
  $$ select plan ? 'prospects_target', level_now from pg_temp.goals() $$,
  $$ values (true, 'Silver'::text) $$,
  'with goals, the plan and the level'
);

-- 2: About me without goals.
reset role;
update public.share_link set items = '{about_me}';
set local role authenticated;
select results_eq(
  $$ select plan, level_now, progress, why from pg_temp.goals() $$,
  $$ values (null::jsonb, null::text, null::jsonb, 'My kids'::text) $$,
  'without goals, still connected: About me only'
);

-- 3: activity targets and progress need goals.
reset role;
update public.share_link set items = '{activity_targets,progress}';
set local role authenticated;
select results_eq(
  $$ select plan, progress from pg_temp.goals() $$,
  $$ values (null::jsonb, null::jsonb) $$,
  'activity targets and progress are hidden without goals'
);

-- 4: the member turns tasks on.
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
update public.share_link set items = '{goals,tasks}';
select is(
  (select items from public.share_link),
  '{goals,tasks}'::public.share_item[],
  'the member chooses goals and tasks'
);

-- 6: the lead cannot.
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
select is_empty(
  $$ update public.share_link set items = '{}' returning 1 $$,
  'the lead does not change what is shared'
);

select * from finish();
rollback;
