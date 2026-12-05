-- Her name for a step (#607): an Undo of its tick brings it back, and a tick
-- clears it even when her position doesn't move (a one-step repeating
-- workflow). Same signatures. Follows 20261205110307_step_corrections.sql.

-- An update that sets step_label itself (Undo) keeps it.
create or replace function public.person_step_label_reset() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if (new.at_position is distinct from old.at_position
      or new.workflow_id is distinct from old.workflow_id)
     and new.step_label is not distinct from old.step_label then
    new.step_label := null;
  end if;
  return new;
end $$;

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
    set at_position = public.position_after(p_step), last_tick = p_on,
        step_label = null
    where id = p_person
    returning * into moved;
  return moved;
end $$;

create or replace function public.skip_step(p_person uuid, p_step uuid, p_today date)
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
    set at_position = public.position_after(p_step), last_tick = p_today,
        step_label = null
    where id = p_person
    returning * into moved;
  return moved;
end $$;

-- As in 20261024202500_undo_tick.sql; the name she gave the step, which the
-- entry kept, comes back with it.
create or replace function public.undo_step(
  p_person uuid, p_step uuid, p_on date, p_last_tick date, p_updated_at timestamptz
) returns public.person
language plpgsql security definer set search_path = '' as $$
declare
  target public.person;
  step public.workflow_step;
  entry uuid;
  entry_text text;
  saved public.person;
begin
  select * into target from public.person
    where id = p_person and owner_id = (select auth.uid())
    for update;
  select * into step from public.workflow_step
    where id = p_step and owner_id = (select auth.uid());
  select a.id, a.text into entry, entry_text from public.activity a
    where a.person_id = p_person and a.kind = 'step'
      and a.happened_on = p_on and a.created_at = p_updated_at;
  if target.id is null or step.id is null or entry is null
    or target.updated_at is distinct from p_updated_at
    or target.workflow_id is distinct from step.workflow_id
    or target.at_position is distinct from public.position_after(p_step)
    or target.last_tick is distinct from p_on then
    raise exception 'the tick of step % on person % cannot be undone', p_step, p_person
      using errcode = 'P0002';
  end if;

  delete from public.activity where id = entry;
  -- The same transaction started their LRP: stop it, as if never started.
  if exists (
    select 1 from public.activity a
    where a.person_id = p_person and a.kind = 'loyalty_start'
      and a.created_at = p_updated_at
  ) then
    delete from public.activity a
      where a.person_id = p_person and a.kind = 'loyalty_start'
        and a.created_at = p_updated_at;
    update public.person
      set loyalty_since = null, loyalty_day = null, loyalty_checked_for = null
      where id = p_person;
  end if;
  update public.person
    set at_position = step.position, last_tick = p_last_tick,
        step_label = nullif(entry_text, step.label)
    where id = p_person
    returning * into saved;
  return saved;
end $$;
