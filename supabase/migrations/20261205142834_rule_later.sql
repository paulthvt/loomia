-- Later on what the app works out (#607, PR 4): an LRP renewal, an
-- invitation follow-up and what's next come back on a day picked.
-- Additive: three nullable columns; functions keep their signatures.

alter table public.person
  add column loyalty_later_until date,
  add column next_later_until date;
alter table public.event_attendee add column follow_up_later date;

grant update (loyalty_later_until, next_later_until) on public.person to authenticated;
grant update (follow_up_later) on public.event_attendee to authenticated;

-- As in 20261014195033_loyalty_renewal.sql, hidden until the day picked.
create or replace function public.loyalty_renewal_on(p public.person, p_on date) returns date
language sql stable security invoker set search_path = '' as $$
  select r.renewal
  from (
    select case
      when extract(day from p_on) <= p.loyalty_day
        then make_date(extract(year from p_on)::int,
                       extract(month from p_on)::int, p.loyalty_day)
      else (make_date(extract(year from p_on)::int,
                      extract(month from p_on)::int, p.loyalty_day)
            + interval '1 month')::date
    end as renewal
  ) r
  where p.loyalty_since is not null and p.loyalty_day is not null
    and p_on >= r.renewal - 3
    and p.loyalty_checked_for is distinct from r.renewal
    and (p.loyalty_later_until is null or p_on >= p.loyalty_later_until)
$$;

-- As in 20261014195033_loyalty_renewal.sql; checking clears the later.
create or replace function public.check_loyalty(
  p_person uuid, p_renewal date, p_on date, p_text text
) returns public.person
language plpgsql security invoker set search_path = '' as $$
declare
  target public.person;
  saved public.person;
begin
  select * into target from public.person where id = p_person for update;
  if target.id is null then
    raise exception 'no person %', p_person using errcode = 'P0002';
  end if;
  if target.loyalty_since is null then
    raise exception 'person % has no LRP', p_person using errcode = 'P0001';
  end if;
  if target.loyalty_checked_for is not distinct from p_renewal then
    return target;
  end if;
  insert into public.activity (person_id, kind, text, happened_on)
    values (p_person, 'reminder', p_text, p_on);
  update public.person set loyalty_checked_for = p_renewal, loyalty_later_until = null
    where id = p_person
    returning * into saved;
  return saved;
end $$;

-- As in 20261014191609_whats_next.sql, with LRP renewals.
create or replace function public.due_people_count(p_owner uuid, p_on date)
returns int
language sql stable security invoker set search_path = '' as $$
  select count(*)::int from public.person p
  where p.owner_id = p_owner
    and (public.due_on(p) <= p_on
         or public.needs_next(p)
         or public.loyalty_renewal_on(p, p_on) is not null
         or exists (
           select 1 from public.reminder r
           where r.person_id = p.id and r.owner_id = p_owner
             and r.due_on <= p_on)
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

revoke execute on function public.loyalty_renewal_on(public.person, date)
  from public, anon;
revoke execute on function public.check_loyalty(uuid, date, date, text)
  from public, anon;
grant execute on function public.loyalty_renewal_on(public.person, date)
  to authenticated, service_role;
grant execute on function public.check_loyalty(uuid, date, date, text)
  to authenticated;

-- As in 20261014171423_event_invitations.sql; whichever is later wins, so a
-- real follow-up after the day picked counts from that follow-up.
create or replace function public.follow_up_on(a public.event_attendee) returns date
language sql stable security invoker set search_path = '' as $$
  select greatest(coalesce(a.followed_up_on, a.invited_on) + 3, a.follow_up_later)
  where not a.going and public.event_open(a.event_id)
$$;

-- As in 20261205082538_task_person.sql; what's next waits for its day.
create or replace function public.due_people_count(p_owner uuid, p_on date)
returns int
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
                   'UTC'))::date >= p_on))
$$;
