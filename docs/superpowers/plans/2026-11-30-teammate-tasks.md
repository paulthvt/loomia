# Tasks for a connected teammate — Implementation Plan (PR 3 of 3)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** From an event's Follow-ups, the lead can choose **For Julie** and send the task into the connected teammate's Loomia, where it shows **From Pauline**. The lead keeps a record of what was sent, with no status.

**Architecture:** A `security definer` function `send_follow_up` checks the connection (the caller is the lead, the contact is the linked one and on the team, `tasks` is shared). It inserts the task owned by the teammate, with `from_name` set to the lead's first name at that moment, and writes the lead's record row in a new owner-only table `sent_follow_up`, all in one transaction. Every refusal raises the same error. The app learns "Julie gets tasks" from the existing `shared_goals` row (`items` contains `tasks`), through `contactSharingProvider`.

**Tech Stack:** Flutter, flutter_riverpod, Supabase (Postgres migration and pgTAP).

**Spec:** `docs/superpowers/specs/2026-11-30-follow-ups-and-connections-design.md` ("For Marie" parts, "The teammate's side", "Data and access"). Mock: FigCraft, "Follow-ups — #574", frames 4–6 (approved).

## Global Constraints

- No new dependency, no codegen. `fvm flutter`.
- Copy in `app_en.arb` only, every key described, informal register; new keys for new meaning.
- Theme tokens only; `package:loomia/...` imports; `material_ui`.
- Migration via `supabase migration new teammate_tasks`, additive; new table with RLS, owner policies, `revoke all … from anon, authenticated` then explicit grants (`schema_rls_test.sql`).
- **Anti-goals (spec):** the lead never sees whether the task was done, moved, edited or deleted, nor whether the teammate turned tasks off (the "For Julie" choice just isn't offered). The same error for every refusal.
- Goldens through CI; French render check.
- Ticket: a sub-issue of #574 created at PR time; `Closes #<sub>`, `Part of #574` (this one completes it).

## Review Focus

1. Tasks turned off, the contact moved off the team, or the link stopped between opening the sheet and sending: the send fails with the generic message, nothing is recorded, and the sheet stays open with what was typed (Task 1 pgTAP, Task 4 test `a refused send keeps the sheet`).
2. An event with several attendees, or one whose attendee isn't linked: there is no "For" choice and the follow-up is for me (Task 5 tests).
3. The teammate's copy carries nothing that points back: no `event_id`, and `from_name` is the lead's first name. An empty first name gives no "From" line (Task 1 pgTAP, Task 3 test).
4. The lead removes a sent record: the teammate's task stays (Task 1 pgTAP).
5. Long French names and titles on the sent rows and the "Envoyer à …" button (Task 7 French render).

---

### Task 1: Migration — `from_name`, `sent_follow_up`, `send_follow_up`

**Files:**
- Create: `supabase/migrations/<ts>_teammate_tasks.sql`
- Create: `supabase/tests/teammate_tasks_test.sql`

**Interfaces — Produces:**
- `public.task.from_name text` (nullable; not in the update grant).
- `public.sent_follow_up (id uuid pk default gen_random_uuid(), owner_id uuid not null default auth.uid() references auth.users on delete cascade, event_id uuid not null, title text not null check (length(trim(title)) > 0), due_on date not null, name text not null, sent_at timestamptz not null default now(), foreign key (event_id, owner_id) references public.event (id, owner_id) on delete cascade)`, plus an index on `(event_id, owner_id)`. RLS: select and delete own. Grants: `select, delete` to authenticated; inserts only through the function.
- `public.send_follow_up(p_event_id uuid, p_person_id uuid, p_title text, p_due_on date) returns void`, `security definer`, `set search_path = ''`.
  - Refuses with `raise exception 'cannot_send' using errcode = 'P0001'` unless all of these hold: the event is the caller's; `p_person_id` is an attendee of it; a `share_link` has `mentor_id = auth.uid()` and `person_id = p_person_id` with `'tasks' = any(items)`; the person is the caller's and `stage = 'team'`; the title is not blank.
  - Inserts `task (owner_id = member, title = trim(p_title), due_on, from_name = coalesce(nullif(trim(lead first_name), ''), null))`. The lead's first name is read from `auth.users.raw_user_meta_data->>'first_name'`.
  - Inserts `sent_follow_up (owner_id = caller, event_id, title, due_on, name = coalesce(nullif(member first name, ''), person.name))`.
  - Execute granted to authenticated only.

- [ ] **Step 1: Write `teammate_tasks_test.sql`.** A is the lead, B the member, C a stranger. A has a team contact P linked to B with items `{goals,tasks}`, and an event E with P attending. Cases:
  1. A sends: B (as B) sees one task with `from_name = 'Anna'`, `event_id is null`; A sees one `sent_follow_up` row named 'Marie'.
  2. As A, `select … from task where owner_id = B` is empty (RLS unchanged).
  3. items `{goals}` (tasks off): `throws_ok(..., 'P0001', 'cannot_send')`.
  4. P moved to `customer`: same error.
  5. C calls with A's event and P: same error.
  6. An event P doesn't attend: same error.
  7. Blank title `'  '`: same error.
  8. A deletes the sent row: B's task is still there.
  9. B can't `update task set from_name` (42501).
  10. A can't `insert into sent_follow_up` directly (42501).
  11. Lead with no first name: `from_name is null`.
- [ ] **Step 2:** `supabase test db`. Expected: FAIL (function missing).
- [ ] **Step 3:** Write the migration.
- [ ] **Step 4:** `supabase migration up --local`, then `supabase test db`. Expected: all pass, including `schema_rls_test.sql`.
- [ ] **Step 5: Commit** `feat(tasks): send a follow-up to a connected teammate`.

### Task 2: Data — `fromName`, sent records, sending

**Files:**
- Modify: `lib/features/tasks/domain/task.dart` (`final String? fromName`, optional), `lib/features/tasks/data/task_repository.dart` (`_columns` + `from_name`; `taskFromRow`), `test/features/tasks/fake_task_repository.dart` (keep `fromName` in copies)
- Create: `lib/features/calendar/domain/sent_follow_up.dart`, `lib/features/calendar/data/follow_up_repository.dart`, `test/features/calendar/fake_follow_up_repository.dart`
- Test: `test/features/calendar/data/follow_up_repository_test.dart` (only the error mapping, as other repository tests do), `test/features/tasks/domain/task_test.dart`

**Interfaces — Produces:**
- `class SentFollowUp { id, eventId, title, dueOn (local midnight), name, sentAt }`.
- `enum SendFailure { refused, network }`.
- `FollowUpRepository`:
  - `Future<void> send({required String eventId, required String personId, required String title, required DateTime dueOn})` throws `SendFailure.refused` on P0001 `cannot_send`, and `SendFailure.network` otherwise.
  - `Future<List<SentFollowUp>> sent(String eventId)`.
  - `Future<void> remove(String id)`.
  - `followUpRepositoryProvider`.
- `sentFollowUpsProvider`: `FutureProvider.autoDispose.family<List<SentFollowUp>, String>` (by event id), oldest `sentAt` first, in `lib/features/calendar/presentation/follow_ups_controller.dart`.
- The fake records `send(e1, p1, Pick her kit, 2026-12-05)`, `remove(id)`, and fails on demand with `failWith`.

- [ ] **Step 1: Failing tests:** `taskFromRow` reads `from_name`; the repository maps a `PostgrestException(code: 'P0001', message: 'cannot_send')` to `SendFailure.refused`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `fvm flutter test test/features/tasks test/features/calendar`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(tasks): tasks know who sent them`.

### Task 3: "From Pauline" on the teammate's side

**Files:**
- Modify: `lib/features/tasks/presentation/task_row.dart` (`detail: detail ?? fromLine` where `fromLine = task.fromName == null ? null : l10n.taskFrom(task.fromName!)`), `lib/features/tasks/presentation/task_page.dart` (the same line under the title)
- Modify: `lib/l10n/app_en.arb`: `taskFrom` "From {name}" (description: on a task someone you're connected with sent you, e.g. your mentor after a call; name is their first name).
- Test: `test/features/tasks/presentation/task_row_test.dart` (create) and `task_page_test.dart`

- [ ] **Step 1: Failing tests:** a row with `fromName: 'Pauline'` shows "From Pauline"; one without shows no "From"; the task page shows "From Pauline".
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `fvm flutter test test/features/tasks test/features/today`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(tasks): a task sent to you says who from`.

### Task 4: The sheet — For me / For Julie

**Files:**
- Modify: `lib/features/tasks/presentation/task_sheet.dart`
- Modify: `lib/l10n/app_en.arb`
- Test: `test/features/tasks/presentation/task_sheet_test.dart`

**Interfaces:**
- Consumes: `FollowUpRepository.send` and `SendFailure` (Task 2).
- Produces: `showTask(context, {required DateTime day, Task? editing, String? eventId, ({String personId, String name})? teammate})`. With `teammate` (and `eventId`) set and not editing:
  - A `SegmentedButton<bool>` at the top: `l10n.followUpForMe` / `l10n.followUpFor(name)`, defaulting to me.
  - With the teammate chosen: only What and Day; time, repeat and note are hidden; a muted line `l10n.followUpForHint(name)`; the save button says `l10n.followUpSend(name)`.
  - Saving calls `send`, then invalidates `sentFollowUpsProvider(eventId)`, closes the sheet, and shows the snackbar `l10n.followUpSent(name)`.
  - `SendFailure.refused` shows a `FormError(l10n.followUpSendFailed(name))` and keeps the sheet and fields; `network` shows the usual network copy.
- ARB:
  - `followUpForMe` "For me"
  - `followUpFor` "For {name}"
  - `followUpForHint` "{name} will find it in their tasks, on that day."
  - `followUpSend` "Send to {name}"
  - `followUpSent` "Added to {name}'s tasks"
  - `followUpSendFailed` "Couldn't add it to {name}'s tasks. Try again later." (neutral on purpose: it must not hint that they turned tasks off)

  Each description says it's the follow-up sheet on an event, and that name is the connected teammate's first name.
- [ ] **Step 1: Failing tests:**
  - `no teammate: no choice`: no "For me".
  - `teammate: For me by default, the usual fields`: "For me" is selected and Note is shown.
  - `For Julie: what and day only, Send to Julie`: Note and the time row are gone; tapping Send calls `send(e1, p1, Pick her kit, <day>)`; the sheet closes and the snackbar "Added to Julie's tasks" shows; no `add(` call on the task fake.
  - `a refused send keeps the sheet`: `failWith = SendFailure.refused` shows the failure line, the sheet stays, and the title is kept.
- [ ] **Step 2:** `fvm flutter test test/features/tasks/presentation/task_sheet_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command, plus `test/features/tasks`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(tasks): send a follow-up to Julie from the sheet`.

### Task 5: Event page — who can get tasks, sent rows

**Files:**
- Modify: `lib/features/calendar/presentation/event_page.dart` (`EventPane`, `EventView`), `lib/features/calendar/presentation/follow_ups_block.dart`, `lib/features/calendar/presentation/report_view.dart` (read-only sent lines), `lib/features/contacts/presentation/contact_page.dart` (pass sent rows to the history report view)
- Modify: `lib/l10n/app_en.arb`; `calendar_preview.dart` (one sent row in `eventReportMobileLight` and `reportViewLight`)
- Test: `test/features/calendar/presentation/event_page_test.dart`, `report_view_test.dart`

**Interfaces:**
- Consumes: `contactSharingProvider(personId)` (existing), `sentFollowUpsProvider` and `FollowUpRepository.remove` (Task 2), `showTask(..., teammate:)` (Task 4).
- Behaviour:
  - `EventPane`: when the type has a report and the event has exactly one attendee, read `contactSharingProvider(attendee.personId)`. If `shared?.items.contains(ShareItem.tasks)` is true, the teammate is `(personId, name: shared.memberFirstName.isEmpty ? person.name : shared.memberFirstName)`; otherwise null. It is passed to the add callback.
  - `FollowUpsBlock` gains `sent` (`List<SentFollowUp>`, default `[]`) and `onRemoveSent` (`void Function(SentFollowUp)?`). After the task rows come sent rows: a forward-arrow icon, the title, `l10n.followUpSentLine(name, day)`, a trailing remove `IconButton` (tooltip `l10n.followUpRemoveSent`), and no ring. The block shows when `report.isNotEmpty || followUps.isNotEmpty || sent.isNotEmpty`.
  - Removing calls `remove`, then invalidates the provider.
  - `ReportView` / `showReportSheet` gain `sent` (`List<SentFollowUp>`, default `[]`) under the same Follow-ups heading: an arrow icon, the title, and the name · day line.
- ARB:
  - `followUpSentLine` "{name} · {day}" (day as a String, formatted by `dayLabel`)
  - `followUpRemoveSent` "Remove from this list" (description: removes your record only; their task stays)
- [ ] **Step 1: Failing tests** (event page harness with `FakeFollowUpRepository` and the sharing fake):
  - `a linked attendee who gets tasks: For Marie in the sheet`
  - `tasks off: no choice`
  - `two attendees: no choice`
  - `a sent row: title, name and day, no ring; remove calls remove`
  - `report view shows sent rows read only`
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `fvm flutter test test/features/calendar test/features/contacts`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(calendar): what you sent stays in the event's follow-ups`.

### Task 6: Stop dialog copy (PR 2 deferred minor)

**Files:** `lib/l10n/app_en.arb`, `lib/features/contacts/presentation/contact_details.dart`, `test/features/contacts/presentation/contact_details_test.dart`
- New keys, replacing `contactStopSharingTitle`/`Body` (and removed from `app_fr.arb`):
  - `contactStopConnectionTitle` "Stop the connection with {name}?"
  - `contactStopConnectionBody` "You won't see what they share or be able to send them tasks. Your own notes stay. To connect again, send a new invite."
- [ ] Test first (the dialog shows the new title), then implement and commit `fix(contacts): stopping a connection says what it ends`.

### Task 7: Checks and PR

- [ ] `dart format .`, `fvm flutter analyze`, `fvm flutter test`, `supabase test db`.
- [ ] French render of the event report, report view and task previews; check the "Envoyer à …" button and the sent lines.
- [ ] `graphify update .`. Final review. Sub-issue, push, PR (Database section: additive; new table with RLS; no Edge Function). Goldens through CI.
