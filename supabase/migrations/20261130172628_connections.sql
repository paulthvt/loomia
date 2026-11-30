-- Connections (#574): the goal-sharing link is now a connection; goals
-- are one switch (volume, level, and what needs them), tasks another (used
-- by sending tasks to a teammate). Existing links keep their goals, tasks
-- off: nobody agreed to them yet. Additive; the released app ignores items
-- it doesn't know (an old build that flips a switch drops them, accepted:
-- two users). docs/superpowers/specs/2026-11-30-follow-ups-and-connections-design.md

update public.share_link
  set items = items || 'goals'::public.share_item
  where not 'goals' = any(items);

alter table public.share_link
  alter column items set default '{goals,activity_targets}';

-- As in 20261031205317_goal_sharing.sql, plan, level and progress only with
-- goals.
create or replace function public.shared_goals(
  p_person_id uuid, p_month date, p_starts timestamptz, p_ends timestamptz
) returns table (
  member_first_name text, items public.share_item[], plan jsonb,
  level_now text, progress jsonb, why text, own_goal text
)
language sql stable security definer set search_path = '' as $$
  select
    coalesce(u.raw_user_meta_data->>'first_name', ''),
    l.items,
    -- Goals are one thing a connection shares (#574): without them, no plan,
    -- level or progress, the link still answers.
    case when 'goals' = any(l.items) then
    (select jsonb_build_object(
              'own_volume_target', m.own_volume_target,
              'team_volume_target', m.team_volume_target,
              'level_target', m.level_target)
            || case when 'activity_targets' = any(l.items) then
                 jsonb_build_object(
                   'prospects_target', m.prospects_target,
                   'customers_target', m.customers_target,
                   'team_members_target', m.team_members_target,
                   'loyalty_target', m.loyalty_target)
               else '{}'::jsonb end
      from public.month_plan m
      where m.owner_id = l.member_id and m.month = p_month)
    end,
    case when 'goals' = any(l.items) then
    (select m.level_actual from public.month_plan m
      where m.owner_id = l.member_id and m.closed_at is not null
      order by m.month desc limit 1)
    end,
    -- The counts only with activity targets: progress is for what is shared.
    case when 'progress' = any(l.items) and 'goals' = any(l.items) then
      (select jsonb_build_object('own_volume', f.own_volume)
              || case when 'activity_targets' = any(l.items) then
                   jsonb_build_object(
                     'prospects', f.prospects,
                     'customers', f.customers,
                     'team_members', f.team_members,
                     'loyalty', f.loyalty)
                 else '{}'::jsonb end
         from public.month_progress_for(
           l.member_id, p_month, p_starts, p_ends) f)
    end,
    case when 'about_me' = any(l.items) then a.why end,
    case when 'about_me' = any(l.items) then a.own_goal end
  from public.share_link l
  join public.person p on p.id = l.person_id and p.owner_id = l.mentor_id
  join auth.users u on u.id = l.member_id
  left join public.about_me a on a.owner_id = l.member_id
  where l.person_id = p_person_id and l.mentor_id = (select auth.uid())
    and p.stage = 'team'
    -- The current month only, as the member's app counts it: the UTC month
    -- or the one beside it, within 14 hours of its UTC bounds for the time
    -- zone. Nothing for another month or a narrower window.
    and p_month in (
      select (date_trunc('month', now() at time zone 'utc')
              + n * interval '1 month')::date
      from generate_series(-1, 1) n)
    and p_starts between (p_month::timestamp at time zone 'utc') - interval '14 hours'
                     and (p_month::timestamp at time zone 'utc') + interval '14 hours'
    and p_ends between ((p_month + interval '1 month') at time zone 'utc') - interval '14 hours'
                   and ((p_month + interval '1 month') at time zone 'utc') + interval '14 hours'
$$;
