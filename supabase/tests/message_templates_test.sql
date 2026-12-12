-- Message templates (#628): one table per user, an optional template on a
-- workflow step, and seed_message_templates for the starter set.
-- Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com'),
  ('00000000-0000-0000-0000-00000000000b', 'b@example.com'),
  ('00000000-0000-0000-0000-00000000000c', 'c@example.com');

-- B: one template, to point at from A.
set local role authenticated;
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000b", "role": "authenticated"}';
insert into public.message_template (id, name, body) values
  ('00000000-0000-0000-0000-0000000000b1', 'Hello', 'Hi {first_name}');

-- A: English defaults, a template of their own, then the starter set.
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000a", "role": "authenticated"}';
select public.seed_workflows('en', current_date);

select lives_ok(
  $$ insert into public.message_template (id, name, body) values
     ('00000000-0000-0000-0000-0000000000a1', 'Mine', 'Hey {first_name}') $$,
  'a template saves'
);
select throws_ok(
  $$ insert into public.message_template (name, body) values ('  ', 'x') $$,
  '23514', null, 'a blank name is refused'
);
select throws_ok(
  $$ insert into public.message_template (name, body) values ('x', ' ') $$,
  '23514', null, 'a blank body is refused'
);
select is(
  (select count(*) from public.message_template
   where id = '00000000-0000-0000-0000-0000000000b1'),
  0::bigint, 'a cannot see b''s templates'
);
select throws_ok(
  $$ update public.workflow_step
     set message_template_id = '00000000-0000-0000-0000-0000000000b1'
     where label = 'Prepare and send' $$,
  '23503', null, 'a step cannot point to b''s template'
);

-- A step with a template of its own keeps it; a renamed step is not linked.
update public.workflow_step
  set message_template_id = '00000000-0000-0000-0000-0000000000a1'
  where label = 'Check they arrived';
update public.workflow_step set label = 'Ask what they thought'
  where label = 'Ask for feedback';

select public.seed_message_templates('en');

select is(
  (select count(*) from public.message_template), 10::bigint,
  'nine starter templates beside their own'
);
select isnt(
  (select message_template_id from public.workflow_step
   where label = 'First contact (offer)'),
  null, 'a default step gets its template'
);
select is(
  (select count(*) from public.workflow_step
   where label = 'Give access to the training' and message_template_id is not null),
  0::bigint, 'a step that is no message gets none'
);
select is(
  (select count(distinct message_template_id) from public.workflow_step
   where label = 'Book the unboxing call'),
  1::bigint, 'the same step in two workflows shares one template'
);
select is(
  (select message_template_id from public.workflow_step
   where label = 'Check they arrived'),
  '00000000-0000-0000-0000-0000000000a1'::uuid, 'seeding keeps a step''s own template'
);
select is(
  (select message_template_id from public.workflow_step
   where label = 'Ask what they thought'),
  null, 'a renamed step is not linked'
);

select public.seed_message_templates('en');
select is(
  (select count(*) from public.message_template), 10::bigint,
  'seeding twice adds nothing'
);

delete from public.message_template where id = '00000000-0000-0000-0000-0000000000a1';
select is(
  (select message_template_id from public.workflow_step
   where label = 'Check they arrived'),
  null, 'delete sets null and keeps the step'
);

-- C: French.
set local request.jwt.claims =
  '{"sub": "00000000-0000-0000-0000-00000000000c", "role": "authenticated"}';
select public.seed_workflows('fr', current_date);
select public.seed_message_templates('fr');
select isnt(
  (select message_template_id from public.workflow_step
   where label = 'Premier contact (proposition)'),
  null, 'french labels link'
);
select is(
  (select t.name from public.workflow_step s
   join public.message_template t on t.id = s.message_template_id
   where s.label = 'Confirmation de réception'),
  'Échantillons · réception', 'names put the topic first'
);

select * from finish();
rollback;
