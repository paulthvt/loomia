# Connections — Implementation Plan (PR 2 of 3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The goal-sharing link becomes a **connection**. Sharing goals is a switch the teammate can turn off and stay connected, and a new **Get tasks from {name}** switch is stored for PR 3 to use.

**Architecture:** Two new `share_item` values, `goals` and `tasks`, live in the existing `share_link.items` array. Existing links are backfilled with `goals`. `shared_goals` returns plan, level and progress only when `goals` is shared, and still returns the row for any link, so the lead's app knows the contact is connected. The member's accept screen and Sharing page share one switch list widget. The lead's contact page shows "Connected with {name}" and its own notes when no goals are shared.

**Tech Stack:** Flutter, flutter_riverpod, Supabase (Postgres migrations and pgTAP).

**Spec:** `docs/superpowers/specs/2026-11-30-follow-ups-and-connections-design.md` ("The connection", "Data and access").

## Global Constraints

- No new dependency. No codegen.
- Copy: English only in `lib/l10n/app_en.arb`, every key described, informal register. No "upline/downline/recruit". Where a string's meaning changes, use a **new key** (so French falls back to English until Weblate catches up, never stale "share your goals" copy) and delete the old key once nothing uses it.
- Theme tokens only, `package:material_ui/material_ui.dart`, `package:loomia/...` imports.
- Migrations via `supabase migration new`, additive. Run `supabase test db` (local stack: `colima start`, `DOCKER_HOST=unix://$HOME/.colima/default/docker.sock supabase start`, `supabase migration up --local`).
- Flutter via `fvm flutter` (the project pins 3.50.1).
- Goldens: CI only (README → *Golden tests*). French render check on touched previews.
- Ticket: a sub-issue of #574 for this PR, created at PR time. The PR says `Closes #<sub>` and `Part of #574`.
- **Deviation from the spec, flagged to the user:** the spec stored the two switches as `share_link` columns, because the released app rewrites the whole `items` array and would wipe values it doesn't know. The user said released-app compatibility doesn't matter yet (only two users), so they are `share_item` values instead: no new columns, no new accept function, no `my_share` change. The cost: an old build that flips a switch drops `goals`/`tasks` until the next toggle on a new build.

## Review Focus

1. Goals off, About me on: the lead sees About me and their own volume and level notes, not "hasn't set this yet" (Task 4 test `goals off, about me on`).
2. Goals off: activity targets and progress are hidden from the lead even when their items are still stored (Task 1 pgTAP 3, Task 4 test).
3. Turning goals off on the member's side greys the activity targets and progress switches but keeps their values, so turning goals back on restores them (Task 2 test `sub-switches follow goals`).
4. A link from before this PR keeps showing goals (backfill) and has tasks off (Task 1 manual check).
5. The member's name is missing (empty first name): every new string has its no-name form (Task 2 and Task 4 tests).

---

### Task 1: Migrations — `goals` and `tasks` items, `shared_goals` gated

**Files:**
- Create: `supabase/migrations/<ts>_connection_items.sql`: only `alter type public.share_item add value if not exists 'goals'; … 'tasks';`. Postgres can't use a new enum value in the transaction that adds it, so this is a separate file.
- Create: `supabase/migrations/<ts+1>_connections.sql`:
  - `update public.share_link set items = items || 'goals'::public.share_item where not 'goals' = any(items);`
  - `alter table public.share_link alter column items set default '{goals,activity_targets}';`
  - `create or replace function public.shared_goals(...)` with the same signature and return type as `20261031205317_goal_sharing.sql`. `plan`, `level_now` and `progress` are non-null only when `'goals' = any(l.items)`; `why`/`own_goal` stay as before. The row is still returned for any link (same `where`).
- Create: `supabase/tests/connections_test.sql`

**Interfaces:**
- Produces: `share_item` values `goals` and `tasks`. `shared_goals` gives zero rows for a non-linked contact and one row per link, with plan/level/progress only when `goals` is shared.

- [ ] **Step 1: Write `connections_test.sql`.** Same setup as `goal_sharing_test.sql` (mentor, member, team contact, a month plan, a closed month, about_me), with the link inserted as superuser with explicit `items`. Cases:
  1. items `{goals,activity_targets}`: `plan ? 'prospects_target'` is true and `level_now` is not null.
  2. items `{about_me}` (no goals): one row; `plan`, `level_now` and `progress` are null; `why` equals the member's.
  3. items `{activity_targets,progress}` without goals: `plan` and `progress` are null.
  4. As the member: `update share_link set items = '{goals,tasks}'` succeeds and reads back.
  5. Default `items` on a link inserted without items is `{goals,activity_targets}`.
- [ ] **Step 2:** `supabase test db`. Expected: FAIL (invalid enum value).
- [ ] **Step 3:** Write both migrations.
- [ ] **Step 4:** `supabase migration up --local`, then `supabase test db`. Expected: all pass, including `goal_sharing_test.sql`. If its cases insert links without `goals`, add `goals` to their items: that is what the backfill does to real links. Ledger it.
- [ ] **Step 5:** Manual backfill check: `psql` on the local db shows existing `share_link` rows with `goals` and without `tasks`.
- [ ] **Step 6: Commit** `feat(sharing): goals and tasks as things a connection shares`.

### Task 2: Domain + shared switch list (member side)

**Files:**
- Modify: `lib/features/sharing/domain/share_item.dart` (add `goals` ↔ `'goals'`, `tasks` ↔ `'tasks'`)
- Create: `lib/features/sharing/presentation/share_switches.dart`
- Modify: `lib/l10n/app_en.arb`
- Test: `test/features/sharing/presentation/share_switches_test.dart`

**Interfaces:**
- Produces:
  - `ShareItem.goals` and `ShareItem.tasks`; `const Set<ShareItem> acceptDefaults = {ShareItem.goals, ShareItem.activityTargets, ShareItem.tasks};` in `share_item.dart`.
  - `ShareSwitches({required Set<ShareItem> items, required String name, required void Function(ShareItem item, bool on)? onChanged})`: a `SettingsGroup` of `SwitchListTile`s in this order: goals, activity targets, progress, about me, tasks. Activity targets and progress get `onChanged: null` (disabled, value kept) while goals is off. `onChanged` null disables everything (busy). `name` empty uses the no-name strings.
- ARB (new keys):
  - `shareItemGoals`: "Your volumes and level for the month". Description: a switch, the goals shared with the person who invited them.
  - `shareItemTasks`: "Get tasks from {name}" (placeholder name String). Description: a switch; when on, the person who invited them can add tasks to their Loomia, e.g. after a mentoring call.
  - `shareItemTasksNoName`: "Get tasks they send you"
- [ ] **Step 1: Failing tests** in `share_switches_test.dart`:
  - `five switches in order`: the titles appear top to bottom: "Your volumes and level for the month", activity targets, progress, About me, "Get tasks from Marie".
  - `sub-switches follow goals`: with items `{activityTargets}` (goals off), the activity targets switch is disabled and still `value: true`; tapping goals calls `onChanged(ShareItem.goals, true)`.
  - `no name`: name '' shows "Get tasks they send you".
  - `ShareItem.parse('tasks') == ShareItem.tasks` and `ShareItem.goals.stored == 'goals'` (put this in `test/features/sharing/domain/share_item_test.dart`).
- [ ] **Step 2:** `fvm flutter test test/features/sharing`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sharing): one switch list for what a connection shares`.

### Task 3: Accept screen and Sharing page use it, with connection copy

**Files:**
- Modify: `lib/features/sharing/presentation/accept_invite.dart` (`_buildPreview`: the `SettingsGroup` becomes `ShareSwitches`; initial `_items = Set.of(acceptDefaults)`)
- Modify: `lib/features/sharing/presentation/sharing_page.dart` (`_LinkedStateState.build`: same; `_toggle` unchanged)
- Modify: `lib/features/sharing/presentation/invite_sheet.dart`, `lib/features/sharing/presentation/invite_link_page.dart` where they use the renamed keys
- Modify: `lib/l10n/app_en.arb`
- Test: `test/features/sharing/presentation/accept_invite_test.dart`, `sharing_page_test.dart`, `invite_sheet_test.dart` (update expectations)

**Interfaces:**
- Consumes: `ShareSwitches`, `acceptDefaults` (Task 2).
- ARB, new keys replacing old ones (delete each old key once unused):
  - `inviteConnectWith` "Connect with {name}?", `inviteConnectWithNoName` "Accept this invite?" (replace `inviteShareWith*`)
  - `inviteConnect` "Connect" (replaces `inviteAccept`)
  - `inviteConnectBody` "Choose what {name} sees. You can change it any time in Settings → Sharing." and `inviteConnectBodyNoName` "Choose what they see. You can change it any time in Settings → Sharing." (new, under the title)
  - `inviteErrorAlreadyConnected` "You're already connected with someone. Stop that first in Settings → Sharing." (replaces `inviteErrorAlreadySharing`)
  - `sharingConnectedWith` "You're connected with {name}", `sharingConnectedNoName` "You're connected" (replace `sharingLinkedWith`/`sharingLinkedNoName`)
  - `sharingStopConnectionBody` "They will no longer see what you share, nor send you tasks." (replaces `sharingStopBody`)
  - `inviteSheetConnectTitle` "Invite {name} to connect" (replaces `inviteSheetTitle`)
  - `inviteAlwaysShared` and `inviteAlwaysSharedBadge` are deleted (goals is now a switch).
  - Wherever `sharingWithNoName` says "Sharing your goals", the new `sharingConnectedShort` "Connected" replaces it.
- [ ] **Step 1: Update the tests first:**
  - accept: the default switches are goals on, activity targets on, progress off, about me off, tasks on. Accepting calls the fake with items `{goals, activityTargets, tasks}`. Turning goals off then accepting sends no `goals`.
  - sharing page: shows "You're connected with Marie" and turning tasks on calls `setItems` containing `tasks`.
  - invite sheet title "Invite Marie to connect".
- [ ] **Step 2:** `fvm flutter test test/features/sharing`. Expected: FAIL on the new copy and defaults.
- [ ] **Step 3:** Implement and rename keys; `fvm flutter gen-l10n`; `rg` that no old key is left in `lib`.
- [ ] **Step 4:** `fvm flutter analyze` reports "No issues found!"; `fvm flutter test test/features/sharing test/features/onboarding test/features/settings`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(sharing): accepting an invite connects, goals and tasks are switches`.

### Task 4: Lead's contact page when no goals are shared

**Files:**
- Modify: `lib/features/sharing/domain/shared_goals.dart` (add `bool get sharesGoals => items.contains(ShareItem.goals);`)
- Modify: `lib/features/contacts/presentation/contact_details.dart` (`sharedSection` and the `aimingFor` rows about 554–745)
- Modify: `lib/l10n/app_en.arb`
- Test: `test/features/contacts/presentation/contact_details_test.dart`

**Interfaces:**
- Consumes: `ShareItem.goals` (Task 2).
- Behaviour:
  - With `shared.sharesGoals` false, the shared card drops the level, plan and activity rows. Its header becomes `contactConnectedWith` "Connected with {name}" with the same ⋮ → Stop sharing menu. If About me is shared, the card shows only why and own goal; otherwise it has no card body.
  - The aiming-for rows the lead typed (level now, aiming for, each month) show again, as when not shared: replace `if (shared == null)` with `if (shared == null || !shared.sharesGoals)`.
  - The invite button: `contactInviteToConnect` "Invite to connect" (replaces `contactInviteToShare`).
- ARB: `contactConnectedWith` "Connected with {name}" (description: header on a team member's contact when they accepted the invite but share no goals; the menu stops the connection).
- [ ] **Step 1: Failing tests** in `contact_details_test.dart` (follow the existing shared-goals tests' setup):
  - `goals off, about me on`: items `{aboutMe}`, plan null. Shows "Connected with Marie", the shared why, the lead's own typed level and monthly volume, and no "hasn't set this" text.
  - `goals off, activity targets stored`: items `{activityTargets, progress}`, plan non-null in the fake row. No "New prospects" row.
  - `invite button says Invite to connect`.
- [ ] **Step 2:** `fvm flutter test test/features/contacts/presentation/contact_details_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `fvm flutter test test/features/contacts`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(contacts): a connected teammate who shares no goals`.

### Task 5: Checks and PR

- [ ] **Step 1:** `dart format .`, `fvm flutter analyze` ("No issues found!"), `fvm flutter test`, `supabase test db`.
- [ ] **Step 2:** French render: `fvm flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`. Open the contact and settings previews that changed and check them.
- [ ] **Step 3:** `graphify update .`
- [ ] **Step 4:** Open the sub-issue, push, open the PR. Database section: additive (enum values, backfill that adds `goals`, new default, `shared_goals` body with the same signature); no Edge Function. A released build ignores unknown items, and an old build flipping a switch drops `goals`/`tasks` (accepted). Regenerate goldens through CI if any changed.
