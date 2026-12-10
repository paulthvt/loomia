-- The app saves a correction with an upsert, which PostgREST sends as
-- `on conflict (event_id, step_id) do update set event_id = ..., step_id = ...`:
-- every column it writes needs UPDATE, the key included (#631). RLS and the
-- composite foreign keys still keep a row on its owner's event and step.
grant update (event_id, step_id) on public.event_step_override to authenticated;
