-- Check and undo a date, returning the date (#677). The functions of
-- 20261219212533_person_dates.sql return the person, and PostgREST reads its
-- embedded person_date in the snapshot of the call: from before the update,
-- so the app got the date unchecked. These read the row inside the function,
-- after the write. Same logic and errors: they call the old ones, which the
-- released app still uses.
create function public.check_person_date_row(
  p_date uuid, p_occurrence date, p_on date, p_text text
) returns public.person_date
language plpgsql security invoker set search_path = '' as $$
declare
  result public.person_date;
begin
  perform public.check_person_date(p_date, p_occurrence, p_on, p_text);
  select * into result from public.person_date where id = p_date;
  return result;
end;
$$;

revoke execute on function public.check_person_date_row(uuid, date, date, text)
  from public, anon;
grant execute on function public.check_person_date_row(uuid, date, date, text)
  to authenticated;

create function public.undo_check_person_date_row(
  p_date uuid, p_occurrence date, p_previous date, p_previous_later date, p_updated_at timestamptz
) returns public.person_date
language plpgsql security invoker set search_path = '' as $$
declare
  result public.person_date;
begin
  perform public.undo_check_person_date(
    p_date, p_occurrence, p_previous, p_previous_later, p_updated_at
  );
  select * into result from public.person_date where id = p_date;
  return result;
end;
$$;

revoke execute on function public.undo_check_person_date_row(uuid, date, date, date, timestamptz)
  from public, anon;
grant execute on function public.undo_check_person_date_row(uuid, date, date, date, timestamptz)
  to authenticated;
