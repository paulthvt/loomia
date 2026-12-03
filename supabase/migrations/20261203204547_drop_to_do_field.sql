-- #599: the To do block (follow-up tasks, #574) replaces Mentorat's free-text
-- "To do" / "À faire" report field. New accounts lost it in
-- 20261130131115_follow_ups.sql; this removes it from the Mentorat types
-- seeded before, and from reports where it was left empty. A written one
-- stays: nothing typed is lost. Other types keep their fields (their own).
-- Data-only and safe for the released app: it reads report_fields and
-- report as they are.
create function public.drop_to_do_field() returns void
language sql security invoker set search_path = '' as $$
  update public.event e
    set report = (
      select case when count(*) = 0 then null
                  else jsonb_agg(r.entry order by r.n) end
      from jsonb_array_elements(e.report) with ordinality r(entry, n)
      where not (r.entry->>'label' in ('To do', 'À faire')
                 and trim(coalesce(r.entry->>'text', '')) = ''))
    from public.event_workflow w
    where w.id = e.event_workflow_id and w.name in ('Mentoring', 'Mentorat')
      and e.report is not null
      and exists (
        select 1 from jsonb_array_elements(e.report) x
        where x->>'label' in ('To do', 'À faire')
          and trim(coalesce(x->>'text', '')) = '');
  update public.event_workflow
    set report_fields = array_remove(array_remove(report_fields, 'To do'), 'À faire')
    where name in ('Mentoring', 'Mentorat')
      and report_fields && '{"To do","À faire"}';
$$;

revoke execute on function public.drop_to_do_field()
  from public, anon, authenticated;

select public.drop_to_do_field();
