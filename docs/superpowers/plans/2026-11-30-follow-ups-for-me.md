# Follow-ups for me — Implementation Plan (PR 1 of 3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An event whose type has a report gets a **Follow-ups** block at the end of its report. Each follow-up is one of the user's own tasks, linked to the event, and shows on Today, in Tasks, in the event, and in the report view.

**Architecture:** `task` gets a nullable `event_id` (FK to the owner's event, `on delete set null`). A follow-up is a plain task with that id, created through the existing task sheet. The event page and the report view filter the already-loaded `tasksProvider` by event id, so there's no new query. New accounts' Mentorat template drops "To do".

**Tech Stack:** Flutter, flutter_riverpod, Supabase (Postgres migration and pgTAP).

**Spec:** `docs/superpowers/specs/2026-11-30-follow-ups-and-connections-design.md` (sections "Follow-ups on the event" and "The Mentorat template"; the "For Marie" parts are PR 3).

## Global Constraints

- No new dependency. No codegen.
- Copy: English only in `lib/l10n/app_en.arb`, every key with a description, informal register. EN "Follow-ups", and the description must steer French to "Suites à donner", never "Tâches" (it would clash with the Checklist's "Liste de tâches").
- Theme tokens only (`AppSpacing`, `AppRadii`, `colorScheme`, `LoomiaColors`); `package:material_ui/material_ui.dart`; `package:loomia/...` imports.
- Migration additive only, via `supabase migration new follow_ups`; RLS and grant rules from docs/architecture.md → Backend; `schema_rls_test.sql` must pass.
- Goldens: never commit locally made ones; regenerate through CI (README → *Golden tests*).
- Before calling it done: `dart format .`, `flutter analyze` reports "No issues found!", `flutter test` and `supabase test db` pass, plus a French preview render check (`flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`, PNGs in `build/review/goldens_fr/`).
- Ticket: open a sub-issue of #574 for this PR on the project board. The PR says `Closes #<sub-issue>` and `Part of #574`.
- **Deviation from the spec, flagged to the user:** the spec describes a "small sheet: title, day". This plan reuses the existing task sheet (title, note, day, time, repeat), which is less code. The spec's non-goal "no repeat or time at creation" was only there to keep it simple. PR 3 hides those fields when the follow-up is for a teammate.

## Review Focus

1. An event whose type has no report (a group type, or an empty template) never shows the block, but an event that **already has follow-ups** keeps showing them even after its type changes (Task 4 test `follow-ups stay visible after the template is emptied`).
2. Deleting the event keeps its follow-ups as plain tasks (Task 1 pgTAP, Task 4 test `deleted event leaves its tasks on Today` is covered by the FK; the UI test asserts the task stays in `tasksProvider`).
3. Default day: the day after the event when that is today or later, else tomorrow (Task 2 `followUpDay` tests, both branches plus the event happening today).
4. Ticking a follow-up from the event page also ticks it on Today, because both read `tasksProvider` (Task 4 test `ticking on the event ticks the task`).
5. Another user's event id can't be put on my task (Task 1 pgTAP, FK on `(event_id, owner_id)`).

Known ceiling, accepted: a report entry with no text but with follow-ups is not reachable from "Previous report" or the history, because both need `event.report != null`. Fine until a user hits it.

---

### Task 0: Figma mock (gate)

**Files:** Figma file `spz2vsSK8gbt1Ok2rW1sdQ`, page "04 — Screens (Light)", new section "Follow-ups — #574".

- [ ] **Step 1:** Mock the event page with a report and a Follow-ups block (phone 390 wide, web desktop pane). Show two of my rows (one done) and "+ Add a follow-up". Leave room for a "Marie · Fri 5 Dec" row (PR 3, drawn greyed).
- [ ] **Step 2:** Mock the report view (sheet and side panel) with a read-only follow-ups list.
- [ ] **Step 3:** Show the user and wait for approval before Task 4. Tasks 1–3 may go ahead meanwhile.

### Task 1: Migration — `task.event_id`, Mentorat without "To do"

**Files:**
- Create: `supabase/migrations/<ts>_follow_ups.sql` (from `supabase migration new follow_ups`)
- Create: `supabase/tests/follow_ups_test.sql`
- Modify: `supabase/tests/mentorat_defaults_test.sql:73,141` only where it asserts what `seed_workflows` gives a **new** account. Assertions on the backfill of existing accounts stay.

**Interfaces:**
- Produces: column `public.task.event_id uuid null`, FK `(event_id, owner_id) references public.event (id, owner_id) on delete set null (event_id)`, index `task_event_id_owner_id_idx on public.task (event_id, owner_id)`. Insertable (table-level `insert` grant already exists). **Not** added to the update grant.

- [ ] **Step 1: Write `follow_ups_test.sql`** (pgTAP, same setup style as `event_report_test.sql`, two users a and b):
  1. As a: insert a task with `event_id` = a's event; `results_eq` reads it back.
  2. As a: insert a task with `event_id` = b's event: `throws_ok(..., '23503')`.
  3. As a: `update task set event_id = …`: `throws_ok(..., '42501')` (not in the update grant).
  4. Delete a's event: the task still exists and its `event_id is null`.
  5. `seed_workflows('en', …)` for a fresh user: Mentorat `report_fields = '{"Topics covered","Actions done, in progress and planned","Issues encountered","Other"}'`.
  6. Same with `'fr'`: `'{"Sujets abordés","Actions faites / en cours et prévues","Problématiques rencontrées","Divers"}'`.
- [ ] **Step 2:** Run `supabase test db`. Expected: follow_ups_test fails (no column).
- [ ] **Step 3: Write the migration.** Add the column, FK and index above. Then `create or replace function public.seed_workflows(p_lang text, p_today date)`: copy the body from `20261109212601_mentorat_defaults.sql:8` (the latest definition) word for word, and only remove `'À faire', ` and `'To do', ` from the Mentorat arrays. Header comment: why, additive, safe for the released app.
- [ ] **Step 4:** Update `mentorat_defaults_test.sql` as described under Files.
- [ ] **Step 5:** Run `supabase test db`. Expected: all pass, including `schema_rls_test.sql`.
- [ ] **Step 6: Commit** `feat(tasks): link a task to the event it follows up`.

### Task 2: Domain and data — `Task.eventId`, `followUpsOf`, `followUpDay`

**Files:**
- Modify: `lib/features/tasks/domain/task.dart`, `lib/features/tasks/data/task_repository.dart`, `lib/features/tasks/presentation/tasks_controller.dart`, `test/features/tasks/fake_task_repository.dart`
- Test: `test/features/tasks/domain/task_test.dart` (add to the existing file or create it), `test/features/tasks/presentation/tasks_controller_test.dart`

**Interfaces:**
- Produces:
  - `Task.eventId`: `final String? eventId`, optional named constructor parameter (default null), so existing call sites don't change.
  - `TaskRepository.add(TaskDraft draft, {String? eventId})`: writes `event_id` only when non-null. `_columns` gains `event_id`, and `taskFromRow` reads it.
  - `TasksController.add(TaskDraft draft, {String? eventId})`.
  - `List<Task> followUpsOf(List<Task> tasks, String eventId)` in `task.dart`: the tasks with that `eventId`, open first, then by `dueOn`, then `createdAt`.
  - `DateTime followUpDay(DateTime eventDay, DateTime today)` in `task.dart`: local midnight of the later of `eventDay + 1 day` and `today + 1 day`.
  - The fake's `add` records `add(<title>, <day>, event: <id>)` when `eventId` is set, and keeps `eventId` on the stored task.

- [ ] **Step 1: Write the failing tests:**
  - `followUpDay`: event 2026-12-03, today 2026-11-30 gives 2026-12-04. Event 2026-11-20, today 2026-11-30 gives 2026-12-01. Event today (2026-11-30) gives 2026-12-01.
  - `followUpsOf`: drops tasks of other events and tasks with no event; an open task comes before a done one even when the done one is due earlier.
  - Controller: `add(draft, eventId: 'e1')` puts a task with `eventId == 'e1'` in state, and the fake's calls contain `add(Call, 2026-12-01, event: e1)`.
- [ ] **Step 2:** Run `flutter test test/features/tasks`. Expected: FAIL (undefined names).
- [ ] **Step 3:** Implement the interfaces above.
- [ ] **Step 4:** Run `flutter test test/features/tasks`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(tasks): tasks know the event they follow up`.

### Task 3: Task sheet takes an event

**Files:**
- Modify: `lib/features/tasks/presentation/task_sheet.dart:27-44`
- Test: `test/features/tasks/presentation/task_sheet_test.dart`

**Interfaces:**
- Consumes: `TasksController.add(draft, {eventId})` (Task 2).
- Produces: `showTask(BuildContext context, {required DateTime day, Task? editing, String? eventId})`. When adding, `eventId` goes to `add`; it's ignored when editing.

- [ ] **Step 1: Failing test** `adds a follow-up for the event`: open `showTask(day: 2026-12-01, eventId: 'e1')`, type "Call", save. The fake's calls contain `add(Call, 2026-12-01, event: e1)`.
- [ ] **Step 2:** Run it. Expected: FAIL (no `eventId` parameter).
- [ ] **Step 3:** Thread `eventId` through `_TaskForm` to the add call.
- [ ] **Step 4:** Run `flutter test test/features/tasks`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(tasks): create a task from an event`.

### Task 4: Follow-ups block on the event page (after Task 0 approval)

**Files:**
- Create: `lib/features/calendar/presentation/follow_ups_block.dart`
- Modify: `lib/features/calendar/presentation/event_page.dart` (`EventPane.build` about 148–165; `EventView` fields about 392–426; the list children, right after the `ReportEditor` at about 515)
- Modify: `lib/l10n/app_en.arb`, `lib/features/calendar/presentation/calendar_preview.dart` (`eventReportMobileLight`, about line 143: add two follow-ups to its fake tasks)
- Test: `test/features/calendar/presentation/event_page_test.dart`

**Interfaces:**
- Consumes: `followUpsOf`, `followUpDay` (Task 2), `showTask(..., eventId:)` (Task 3), `toggleTask(context, ref, task)` (existing), `TaskRow` (existing).
- Produces:
  - `FollowUpsBlock({required List<Task> tasks, required VoidCallback onAdd, required void Function(Task) onOpen, required void Function(Task) onToggle})`: a `SectionHeader`-styled sub-heading `l10n.eventFollowUps`, one `TaskRow` per task inside a `LoomiaCard` (dividers as in the Checklist), then a `TextButton.icon` (add icon) `l10n.eventAddFollowUp`. With no tasks, only the heading and the button.
  - `EventView` gains `followUps` (`List<Task>`, default const []), `onAddFollowUp` (`VoidCallback?`), `onOpenTask` and `onToggleTask` (`void Function(Task)?`). The block shows when `report.isNotEmpty || followUps.isNotEmpty`, below the `ReportEditor`, inside the same padded child list.
  - `EventPane` watches `tasksProvider(owner)`, passes `followUpsOf(tasks, event.id)`, and wires `onAddFollowUp` to `showTask(context, day: followUpDay(event.day, today()), eventId: event.id)`, `onOpenTask` to `showTask(context, day: task.dueOn, editing: task)` and `onToggleTask` to `toggleTask(context, ref, task)`.
- ARB:
  - `eventFollowUps`: "Follow-ups". Description: "Heading of the last block of an event's report: tasks agreed during the meeting, to be done after it, each a task on its day. Not the Checklist (steps from the event type). French: 'Suites à donner', not 'Tâches'."
  - `eventAddFollowUp`: "Add a follow-up". Description: "Button under an event's Follow-ups: creates a task linked to this event."

- [ ] **Step 1: Failing widget tests** in `event_page_test.dart` (use the existing harness with a `FakeTaskRepository`):
  - `shows the follow-ups of this event only`: two tasks with `eventId` 'e1' and one with 'e2'. Exactly two rows, under "Follow-ups".
  - `no follow-ups block on a group event`: a group type event has no "Follow-ups" and no "Add a follow-up".
  - `follow-ups stay visible after the template is emptied`: a type with `reportFields: []`, no report, one task for the event. The row shows.
  - `add opens the sheet on the day after the event`: an event on a future day D. Tap "Add a follow-up", type "Send guide", save. Calls contain `add(Send guide, D+1, event: e1)` and the row appears.
  - `ticking on the event ticks the task`: tap the ring. Calls contain `setDone(<id>, <today>)`, and `tasksProvider` state has the task done.
- [ ] **Step 2:** Run `flutter test test/features/calendar/presentation/event_page_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement the interfaces above, add the ARB keys, run `flutter gen-l10n` if the build doesn't do it on its own, and update the preview.
- [ ] **Step 4:** Run `flutter test test/features/calendar`. Expected: PASS. Golden mismatch on `event_report_mobile_light` is expected; regenerate it through CI later.
- [ ] **Step 5: Commit** `feat(calendar): follow-ups at the end of an event's report`.

### Task 5: Follow-ups in the report view (previous report, history)

**Files:**
- Modify: `lib/features/calendar/presentation/report_view.dart` (`ReportView`, `showReportSheet`)
- Modify: `lib/features/calendar/presentation/event_page.dart` (the previous-report `showReportSheet` call, about line 511)
- Modify: `lib/features/contacts/presentation/contact_page.dart` (the history `ReportView` at about 242 and the mobile `showReportSheet` call)
- Modify: `lib/features/calendar/presentation/calendar_preview.dart` (`reportViewLight`: add one open and one done follow-up)
- Test: `test/features/calendar/presentation/report_view_test.dart`

**Interfaces:**
- Consumes: `followUpsOf` (Task 2), `eventFollowUps` ARB (Task 4).
- Produces: `ReportView(..., List<Task> followUps = const [])` and `showReportSheet(..., List<Task> followUps = const [])`. Read-only: after the sections, inside the same bordered box, a `labelLarge` heading `eventFollowUps`, then one line per task: a check icon when done or an empty-circle icon when open, the title (struck through when done) and `l10n.reportDay`-style day text. No taps. Nothing shows when the list is empty. Callers pass `followUpsOf(tasks, <that event's id>)` read from `tasksProvider`.

- [ ] **Step 1: Failing tests** in `report_view_test.dart`:
  - `shows follow-ups read only`: one open and one done task. Both titles under "Follow-ups"; the done one is struck through (`TextDecoration.lineThrough`); no `TickRing` and no `InkWell` on them.
  - `no follow-ups heading without follow-ups`: the heading is absent.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Implement, and pass the follow-ups from the event page's previous report and from the contact page.
- [ ] **Step 4:** Run `flutter test`. Expected: PASS apart from the expected golden mismatches (`report_view_light`, `event_report_mobile_light`).
- [ ] **Step 5: Commit** `feat(calendar): show follow-ups when reading a report`.

### Task 6: Checks and PR

- [ ] **Step 1:** `dart format .`, `flutter analyze` ("No issues found!"), `flutter test`, `supabase test db`.
- [ ] **Step 2:** French render: `flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`. Open `build/review/goldens_fr/event_report_mobile_light*.png` and `report_view_light*.png` and check for overflow or truncation in "Ajouter une suite" and in long titles. Fix the layout, not the copy.
- [ ] **Step 3:** `graphify update .`
- [ ] **Step 4:** Push and open the PR (template). Database section: additive (nullable column, FK, index, `seed_workflows` body with the same signature), safe for the released app, no Edge Function. Then regenerate goldens through CI as in README.
