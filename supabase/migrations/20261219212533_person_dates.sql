-- Dates on a contact (#670): birthdays and custom dates, with reminders,
-- checking, and later. Additive: safe for the released app, which never
-- reads this table yet.

create table public.person_date (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid()
    references auth.users on delete cascade,
  person_id uuid not null,
  kind text not null check (kind in ('birthday', 'custom')),
  label text,
  month smallint not null check (month between 1 and 12),
  day smallint not null,
  year smallint check (year between 1900 and 2100),
  remind_ahead smallint check (remind_ahead in (0, 3, 7)),
  checked_for date,
  later_until date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id),
  foreign key (person_id, owner_id)
    references public.person (id, owner_id) on delete cascade,
  check ((kind = 'custom') = (label is not null and length(trim(label)) > 0)),
  -- A day the month has (29 February: a leap year's), so make_date never
  -- raises in person_date_occurrence.
  check (day between 1 and case
    when month = 2 then 29
    when month in (4, 6, 9, 11) then 30
    else 31
  end)
);

create index person_date_person_id_owner_id_idx
  on public.person_date (person_id, owner_id);

create trigger person_date_set_updated_at
  before update on public.person_date
  for each row execute function public.set_updated_at();

alter table public.person_date enable row level security;

create policy person_date_select_own on public.person_date
  for select to authenticated using (owner_id = (select auth.uid()));
create policy person_date_insert_own on public.person_date
  for insert to authenticated with check (owner_id = (select auth.uid()));
create policy person_date_update_own on public.person_date
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
create policy person_date_delete_own on public.person_date
  for delete to authenticated using (owner_id = (select auth.uid()));

revoke all on public.person_date from public, anon, authenticated;
grant select, insert, delete on public.person_date to authenticated;
grant update (kind, label, month, day, year, remind_ahead, checked_for, later_until)
  on public.person_date to authenticated;

-- Clear later_until when the date changes.
create function public.person_date_clear_later() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.month is distinct from old.month or new.day is distinct from old.day then
    new.later_until := null;
  end if;
  return new;
end;
$$;

create trigger person_date_clear_later
  before update on public.person_date
  for each row execute function public.person_date_clear_later();

-- The occurrence of a date in a given year, clamping Feb 29 to Feb 28 in
-- non-leap years.
create function public.person_date_occurrence(
  p public.person_date, p_year int
) returns date
language plpgsql stable security invoker set search_path = '' as $$
declare
  is_leap boolean;
begin
  -- Leap year: divisible by 4, except centuries unless divisible by 400
  is_leap := (p_year % 4 = 0 and p_year % 100 <> 0) or (p_year % 400 = 0);

  if p.month = 2 and p.day = 29 and not is_leap then
    return make_date(p_year, 2, 28);
  else
    return make_date(p_year, p.month, p.day);
  end if;
end;
$$;

revoke execute on function public.person_date_occurrence(public.person_date, int)
  from public, anon;
grant execute on function public.person_date_occurrence(public.person_date, int)
  to authenticated;

-- The occurrence to show on a given day, or null when the date is not due.
-- Returns the occurrence (this year's if >= p_on and in range, else next year's) when:
-- remind_ahead is not null, p_on >= occurrence - remind_ahead,
-- checked_for is distinct from occurrence, and
-- later_until is null or p_on >= later_until.
create function public.person_date_on(
  p public.person_date, p_on date
) returns date
language sql stable security invoker set search_path = '' as $$
  select case
    when p.remind_ahead is null then null
    when p.checked_for is not distinct from occurrence.this_year
         and p_on < occurrence.next_year - p.remind_ahead then null
    when p.checked_for is not distinct from occurrence.next_year then null
    when p.later_until is not null and p_on < p.later_until then null
    when p_on >= occurrence.this_year - p.remind_ahead
         and p_on <= occurrence.this_year then occurrence.this_year
    when p_on >= occurrence.next_year - p.remind_ahead then occurrence.next_year
    else null
  end
  from (
    select
      public.person_date_occurrence(p, extract(year from p_on)::int) as this_year,
      public.person_date_occurrence(p, extract(year from p_on)::int + 1) as next_year
  ) occurrence;
$$;

revoke execute on function public.person_date_on(public.person_date, date)
  from public, anon;
grant execute on function public.person_date_on(public.person_date, date)
  to authenticated;

-- Check a date: insert a reminder activity and set checked_for = p_occurrence,
-- later_until = null. Same occurrence again returns the person unchanged.
-- As check_loyalty (20261205142834_rule_later.sql).
create function public.check_person_date(
  p_date uuid, p_occurrence date, p_on date, p_text text
) returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person_date;
  result public.person;
begin
  select * into target from public.person_date
    where id = p_date and owner_id = (select auth.uid())
    for update;
  if target.id is null then
    raise exception 'date not found or not owned' using errcode = 'P0002';
  end if;
  if target.checked_for is not distinct from p_occurrence then
    select * into result from public.person where id = target.person_id;
    return result;
  end if;
  insert into public.activity (person_id, kind, text, happened_on)
    values (target.person_id, 'reminder', p_text, p_on);
  update public.person_date
    set checked_for = p_occurrence, later_until = null
    where id = p_date;
  select * into result from public.person where id = target.person_id;
  return result;
end;
$$;

revoke execute on function public.check_person_date(uuid, date, date, text)
  from public, anon;
grant execute on function public.check_person_date(uuid, date, date, text)
  to authenticated;

-- Undo a date check: delete the reminder entry and restore checked_for and later_until.
-- As undo_loyalty_check (20261024202500_undo_tick.sql).
create function public.undo_check_person_date(
  p_date uuid, p_occurrence date, p_previous date, p_previous_later date, p_updated_at timestamptz
) returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person_date;
  entry uuid;
  result public.person;
begin
  select * into target from public.person_date
    where id = p_date and owner_id = (select auth.uid())
    for update;
  select a.id into entry from public.activity a
    where a.person_id = target.person_id and a.kind = 'reminder'
      and a.created_at = p_updated_at;
  if target.id is null or entry is null
    or target.updated_at is distinct from p_updated_at
    or target.checked_for is distinct from p_occurrence then
    raise exception 'undo refused' using errcode = 'P0002';
  end if;
  delete from public.activity where id = entry;
  update public.person_date
    set checked_for = p_previous, later_until = p_previous_later
    where id = p_date;
  select * into result from public.person where id = target.person_id;
  return result;
end;
$$;

revoke execute on function public.undo_check_person_date(uuid, date, date, date, timestamptz)
  from public, anon;
grant execute on function public.undo_check_person_date(uuid, date, date, date, timestamptz)
  to authenticated;

-- Replace due_people_count to include dates.
-- From 20261205142834_rule_later.sql, plus date check.
create or replace function public.due_people_count(
  p_owner uuid, p_on date
) returns int
language sql stable security invoker set search_path = '' as $$
  select count(*)::int from public.person p
  where p.owner_id = p_owner
    and (public.due_on(p) <= p_on
         or (public.needs_next(p)
             and (p.next_later_until is null or p.next_later_until <= p_on))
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
                   'UTC'))::date >= p_on)
         or exists (
           select 1 from public.person_date d
           where d.person_id = p.id and d.owner_id = p_owner
             and public.person_date_on(d, p_on) is not null
         ))
$$;

revoke execute on function public.due_people_count(uuid, date)
  from public, anon;
grant execute on function public.due_people_count(uuid, date)
  to authenticated;
