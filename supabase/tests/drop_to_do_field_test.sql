-- #599: the Mentorat "To do" field is gone, replaced by the To do block
-- (follow-up tasks). Reports keep what was written in it. Run with
-- `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000000a', 'a@example.com');
insert into public.event_workflow (id, owner_id, name, is_group, report_fields) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000a', 'Mentoring', false,
   '{"Topics covered","To do","Other"}'),
  ('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-00000000000a', 'Mentorat', false, '{"Sujets abordés","À faire","Divers"}'),
  ('00000000-0000-0000-0000-0000000000c3', '00000000-0000-0000-0000-00000000000a', 'Coaching', false, '{"Notes","To do"}');
insert into public.event (id, owner_id, title, starts_at, event_workflow_id, report) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000a', 'Empty to do', now(), '00000000-0000-0000-0000-0000000000c1',
   '[{"label":"Topics covered","text":"Kit"},{"label":"To do","text":" "},{"label":"Other","text":""}]'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-00000000000a', 'Written to do', now(), '00000000-0000-0000-0000-0000000000c2',
   '[{"label":"Sujets abordés","text":""},{"label":"À faire","text":"Envoyer le guide"}]'),
  ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-00000000000a', 'Only to do', now(), '00000000-0000-0000-0000-0000000000c1',
   '[{"label":"To do","text":""}]');

select public.drop_to_do_field();

select results_eq(
  $$ select name, report_fields from public.event_workflow
     where owner_id = '00000000-0000-0000-0000-00000000000a' order by name $$,
  $$ values ('Coaching'::text, '{"Notes","To do"}'::text[]),
            ('Mentorat', '{"Sujets abordés","Divers"}'),
            ('Mentoring', '{"Topics covered","Other"}') $$,
  'To do leaves the Mentorat types only'
);
select is(
  (select report from public.event where id = '00000000-0000-0000-0000-0000000000e1'),
  '[{"label":"Topics covered","text":"Kit"},{"label":"Other","text":""}]'::jsonb,
  'an empty To do leaves the report'
);
select is(
  (select jsonb_array_length(report) from public.event where id = '00000000-0000-0000-0000-0000000000e2'),
  2, 'a written À faire stays'
);
select is(
  (select report from public.event where id = '00000000-0000-0000-0000-0000000000e3'),
  null, 'a report of only an empty To do is no report'
);
select ok(
  not has_function_privilege('authenticated', 'public.drop_to_do_field()', 'execute'),
  'migration only'
);

select * from finish();
rollback;
