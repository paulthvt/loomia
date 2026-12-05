-- An action can be about a contact (#607, PR 2): reminders become tasks
-- with a person. Ticking one writes their history (it counts as contact, as
-- reminders did); unticking removes that entry. Its repeats keep the person
-- and the event. Additive: the reminder table stays, unread, until PR 5.
-- docs/superpowers/specs/2026-12-04-actions-design.md

alter table public.task add constraint task_id_owner_id_key unique (id, owner_id);

alter table public.task
  add column person_id uuid,
  add foreign key (person_id, owner_id)
    references public.person (id, owner_id) on delete cascade;

create index task_person_id_owner_id_idx on public.task (person_id, owner_id);

grant update (person_id) on public.task to authenticated;

-- The history entry a tick wrote.
alter table public.activity
  add column task_id uuid,
  add foreign key (task_id, owner_id)
    references public.task (id, owner_id) on delete set null (task_id);

create index activity_task_id_idx on public.activity (task_id);

-- Every way of ticking (the app's update, complete_task, undo) goes through
-- done_on, so the history follows it here.
create function public.task_person_history() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.person_id is null then
    return new;
  end if;
  if new.done_on is not null
     and (tg_op = 'INSERT' or old.done_on is null) then
    insert into public.activity (owner_id, person_id, kind, text, happened_on, task_id)
      values (new.owner_id, new.person_id, 'reminder', new.title, new.done_on, new.id);
  elsif tg_op = 'UPDATE' and new.done_on is null and old.done_on is not null then
    delete from public.activity where task_id = new.id;
  end if;
  return new;
end $$;

create trigger task_person_history_on_insert after insert on public.task
  for each row when (new.done_on is not null)
  execute function public.task_person_history();
create trigger task_person_history_on_tick after update of done_on on public.task
  for each row execute function public.task_person_history();

-- As in 20261028093219_task_alert_controls.sql; the next one keeps who and
-- which event it is about.
create or replace function public.complete_task(p_id uuid, p_on date)
returns public.task
language plpgsql security invoker set search_path = '' as $$
declare
  target public.task;
  upcoming date;
  saved public.task;
begin
  select * into target from public.task where id = p_id for update;
  if target.id is null or target.done_on is not null then
    raise exception 'task % cannot be completed', p_id using errcode = 'P0002';
  end if;
  update public.task set done_on = p_on where id = p_id returning * into saved;
  upcoming := public.task_next_on(target, p_on);
  if upcoming is not null then
    insert into public.task (
      title, note, due_on, due_time, alert, repeat_every, repeat_unit,
      repeat_from, repeat_until, scheduled_on, follows_id, person_id, event_id
    ) values (
      target.title, target.note, upcoming, target.due_time, target.alert,
      target.repeat_every, target.repeat_unit, target.repeat_from,
      target.repeat_until, upcoming, p_id, target.person_id, target.event_id
    );
  end if;
  return saved;
end $$;

create or replace function public.delete_task(
  p_id uuid, p_on date, p_following boolean
) returns void
language plpgsql security invoker set search_path = '' as $$
declare
  target public.task;
  upcoming date;
begin
  select * into target from public.task where id = p_id for update;
  if target.id is null then
    raise exception 'task % not found', p_id using errcode = 'P0002';
  end if;
  if target.done_on is null and not p_following then
    upcoming := public.task_next_on(target, p_on);
    if upcoming is not null then
      insert into public.task (
        title, note, due_on, due_time, alert, repeat_every, repeat_unit,
        repeat_from, repeat_until, scheduled_on, person_id, event_id
      ) values (
        target.title, target.note, upcoming, target.due_time, target.alert,
        target.repeat_every, target.repeat_unit, target.repeat_from,
        target.repeat_until, upcoming, target.person_id, target.event_id
      );
    end if;
  end if;
  delete from public.task where id = p_id;
end $$;

-- As in 20261008175557_log_with_reminder.sql, the action being a task.
create function public.log_with_task(
  p_person uuid,
  p_kind public.activity_kind,
  p_text text,
  p_on date,
  p_amount numeric,
  p_task_title text,
  p_task_on date
) returns void
language sql security invoker set search_path = '' as $$
  insert into public.activity (person_id, kind, text, happened_on, amount)
    values (p_person, p_kind, nullif(trim(p_text), ''), p_on, p_amount);
  insert into public.task (person_id, title, due_on)
    values (p_person, trim(p_task_title), p_task_on);
$$;

revoke execute on function public.log_with_task(
  uuid, public.activity_kind, text, date, numeric, text, date
) from public, anon;
grant execute on function public.log_with_task(
  uuid, public.activity_kind, text, date, numeric, text, date
) to authenticated;

-- As in 20261014195033_loyalty_renewal.sql, a task about them in place of a
-- reminder.
create or replace function public.due_people_count(p_owner uuid, p_on date)
returns int
language sql stable security invoker set search_path = '' as $$
  select count(*)::int from public.person p
  where p.owner_id = p_owner
    and (public.due_on(p) <= p_on
         or public.needs_next(p)
         or public.loyalty_renewal_on(p, p_on) is not null
         or exists (
           select 1 from public.task t
           where t.person_id = p.id and t.owner_id = p_owner
             and t.done_on is null and t.due_on <= p_on)
         or exists (
           select 1 from public.event_attendee a
           join public.event e on e.id = a.event_id
           where a.person_id = p.id and a.owner_id = p_owner
             and public.follow_up_on(a) <= p_on
             and (e.starts_at at time zone coalesce(
                   (select s.time_zone from public.notification_settings s
                    where s.owner_id = p_owner),
                   'UTC'))::date >= p_on))
$$;

-- Tasks about someone count as that person, not as tasks.
create or replace function public.due_tasks_count(p_owner uuid, p_on date)
returns int
language sql stable security invoker set search_path = '' as $$
  select count(*)::int from public.task t
  where t.owner_id = p_owner and t.done_on is null and t.due_on <= p_on
    and t.person_id is null
$$;

-- Reminders become tasks about their person, once; follow-ups written from
-- a one-person event become about its attendee. Migration-only.
create function public.copy_reminders_to_tasks() returns void
language sql security invoker set search_path = '' as $$
  insert into public.task (
    owner_id, person_id, title, due_on, created_at,
    repeat_every, repeat_unit, repeat_from, repeat_until, scheduled_on
  )
  select r.owner_id, r.person_id, r.text, r.due_on, r.created_at,
         r.repeat_every, r.repeat_unit, r.repeat_from, r.repeat_until,
         r.scheduled_on
  from public.reminder r
  where not exists (
    select 1 from public.task t
    where t.owner_id = r.owner_id and t.person_id = r.person_id
      and t.title = r.text and t.due_on = r.due_on);

  update public.task t set person_id = (
      select a.person_id from public.event_attendee a where a.event_id = t.event_id)
    where t.event_id is not null and t.person_id is null
      and (select count(*) from public.event_attendee a
           where a.event_id = t.event_id) = 1;
$$;

revoke execute on function public.copy_reminders_to_tasks()
  from public, anon, authenticated;

select public.copy_reminders_to_tasks();
