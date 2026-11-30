-- Tasks for a connected teammate (#574): from an event's follow-ups, the
-- lead sends a task into the teammate's account. Crossing goes through
-- send_follow_up only, which checks the connection; the lead keeps a record
-- of what was sent and learns nothing after (no status, no link back).
-- Additive; safe for the released app.
-- docs/superpowers/specs/2026-11-30-follow-ups-and-connections-design.md

-- Who sent it, their first name as it was then; null for one's own.
-- ponytail: the table-level insert grant lets an owner write it on their own
-- task too; harmless (their own data), revoke per column if that matters.
alter table public.task add column from_name text;

-- The lead's record of what they sent, per event. Owner-only; written by
-- send_follow_up, removed by its owner (the teammate's task stays).
create table public.sent_follow_up (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid()
    references auth.users on delete cascade,
  event_id uuid not null,
  title text not null check (length(trim(title)) > 0),
  due_on date not null,
  name text not null,
  sent_at timestamptz not null default now(),
  foreign key (event_id, owner_id)
    references public.event (id, owner_id) on delete cascade
);

create index sent_follow_up_event_id_owner_id_idx
  on public.sent_follow_up (event_id, owner_id);

alter table public.sent_follow_up enable row level security;

create policy sent_follow_up_select_own on public.sent_follow_up
  for select to authenticated using (owner_id = (select auth.uid()));
create policy sent_follow_up_delete_own on public.sent_follow_up
  for delete to authenticated using (owner_id = (select auth.uid()));

revoke all on public.sent_follow_up from anon, authenticated;
grant select, delete on public.sent_follow_up to authenticated;

-- Sends a follow-up of the caller's event to its attendee, the caller's
-- linked team contact who gets tasks. One error for every refusal, so the
-- caller learns nothing about the other side's switches.
create function public.send_follow_up(
  p_event_id uuid, p_person_id uuid, p_title text, p_due_on date
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  link public.share_link;
  contact public.person;
begin
  select l.* into link from public.share_link l
    join public.person p on p.id = l.person_id and p.owner_id = l.mentor_id
    join public.event e on e.id = p_event_id and e.owner_id = l.mentor_id
    join public.event_attendee a
      on a.event_id = e.id and a.person_id = p.id
    where l.mentor_id = (select auth.uid()) and l.person_id = p_person_id
      and 'tasks' = any(l.items) and p.stage = 'team';
  if link.id is null or length(trim(coalesce(p_title, ''))) = 0
     or p_due_on is null then
    raise exception 'cannot_send' using errcode = 'P0001';
  end if;
  select * into contact from public.person where id = p_person_id;

  insert into public.task (owner_id, title, due_on, from_name)
    values (link.member_id, trim(p_title), p_due_on,
      nullif(trim((select u.raw_user_meta_data->>'first_name'
                   from auth.users u where u.id = link.mentor_id)), ''));
  insert into public.sent_follow_up (owner_id, event_id, title, due_on, name)
    values (link.mentor_id, p_event_id, trim(p_title), p_due_on,
      coalesce(nullif(trim((select u.raw_user_meta_data->>'first_name'
                            from auth.users u where u.id = link.member_id)), ''),
               contact.name));
end $$;

revoke execute on function public.send_follow_up(uuid, uuid, text, date)
  from public, anon;
grant execute on function public.send_follow_up(uuid, uuid, text, date)
  to authenticated;
