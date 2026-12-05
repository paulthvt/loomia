-- Changing a step like any action (#607, PR 3): for one person, a workflow
-- step can be renamed, postponed or skipped; for one event, a checklist step
-- can get its own day or title, or be skipped. The workflow and the event
-- type don't change. Additive; postpone_step keeps its signature.
-- docs/superpowers/specs/2026-12-04-actions-design.md

-- Her name for her current step; gone once her step changes.
alter table public.person
  add column step_label text check (length(trim(step_label)) > 0);

grant update (step_label) on public.person to authenticated;

create function public.person_step_label_reset() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.at_position is distinct from old.at_position
     or new.workflow_id is distinct from old.workflow_id then
    new.step_label := null;
  end if;
  return new;
end $$;

create trigger person_step_label_reset
  before update of at_position, workflow_id on public.person
  for each row execute function public.person_step_label_reset();

-- As in 20261014182848_event_steps.sql, the history under her name for it.
create or replace function public.complete_step(p_person uuid, p_step uuid, p_on date)
returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person;
  step public.workflow_step;
  moved public.person;
begin
  select * into target from public.person where id = p_person for update;
  if target.id is null
    or public.current_step_id(target) is distinct from p_step then
    raise exception 'step % is not the current step of person %', p_step, p_person
      using errcode = 'P0002';
  end if;

  select * into step from public.workflow_step where id = p_step;
  insert into public.activity (person_id, kind, text, happened_on, loyalty_setup)
    values (p_person, 'step', coalesce(target.step_label, step.label), p_on,
            step.loyalty_setup);
  if step.loyalty_setup and target.loyalty_since is null then
    perform public.set_loyalty(p_person, p_on, p_on);
  end if;
  update public.person
    set at_position = public.position_after(p_step), last_tick = p_on
    where id = p_person
    returning * into moved;
  return moved;
end $$;

-- As in 20261014182848_event_steps.sql, for any step, not only event ones:
-- her current step is due on p_until.
create or replace function public.postpone_step(p_person uuid, p_step uuid, p_until date)
returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person;
  step public.workflow_step;
  moved public.person;
begin
  select * into target from public.person where id = p_person for update;
  if target.id is null
    or public.current_step_id(target) is distinct from p_step then
    raise exception 'step % is not the current step of person %', p_step, p_person
      using errcode = 'P0002';
  end if;
  select * into step from public.workflow_step where id = p_step;
  update public.person
    set last_tick = p_until - step.days
    where id = p_person
    returning * into moved;
  return moved;
end $$;

-- Her current step, passed: the next one counts from p_today; no history.
create function public.skip_step(p_person uuid, p_step uuid, p_today date)
returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person;
  moved public.person;
begin
  select * into target from public.person where id = p_person for update;
  if target.id is null
    or public.current_step_id(target) is distinct from p_step then
    raise exception 'step % is not the current step of person %', p_step, p_person
      using errcode = 'P0002';
  end if;
  update public.person
    set at_position = public.position_after(p_step), last_tick = p_today
    where id = p_person
    returning * into moved;
  return moved;
end $$;

revoke execute on function public.skip_step(uuid, uuid, date) from public, anon;
grant execute on function public.skip_step(uuid, uuid, date) to authenticated;

-- A checklist step's own day, title or skip, on one event.
create table public.event_step_override (
  event_id uuid not null,
  step_id uuid not null,
  owner_id uuid not null default auth.uid()
    references auth.users on delete cascade,
  due_on date,
  label text check (length(trim(label)) > 0),
  skipped boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (event_id, step_id),
  foreign key (event_id, owner_id)
    references public.event (id, owner_id) on delete cascade,
  foreign key (step_id, owner_id)
    references public.event_workflow_step (id, owner_id) on delete cascade
);

create trigger event_step_override_set_updated_at
  before update on public.event_step_override
  for each row execute function public.set_updated_at();

alter table public.event_step_override enable row level security;

create policy event_step_override_select_own on public.event_step_override
  for select to authenticated using (owner_id = (select auth.uid()));
create policy event_step_override_insert_own on public.event_step_override
  for insert to authenticated with check (owner_id = (select auth.uid()));
create policy event_step_override_update_own on public.event_step_override
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
create policy event_step_override_delete_own on public.event_step_override
  for delete to authenticated using (owner_id = (select auth.uid()));

revoke all on public.event_step_override from anon, authenticated;
grant select, insert, delete on public.event_step_override to authenticated;
grant update (due_on, label, skipped) on public.event_step_override to authenticated;
