# Actions: one kind of thing to do — design

Date: 2026-12-04. Follows the main tester's remark after #574: "the follow-up
I created after the call isn't tied to the person; on Today I see it but
can't tell who it's for or where it comes from."

## Intent

Loomia grew five ways of saying "something to do": reminders (on a contact),
tasks (on nothing), follow-ups (on an event, #588), tasks sent by a mentor
(#596), and what the app works out from rules (workflow steps, event
checklists, LRP renewals, invitation follow-ups, "what's next"). They have
different names, different rows and different powers: a task can be
postponed and timed, a workflow step can't; a reminder lands in the
contact's history, a follow-up doesn't.

For the user they are all the same thing: **an action** to process. She
needs to (1) find them easily, (2) see at a glance what created each one and
who it's about, and (3) do the same things with any of them: tick, edit,
postpone, remove.

Word: FR **action** (she dislikes "tâche"), EN **task**. "Reminder" and
"follow-up" leave the UI.

## Goals

- One action concept in the UI: same row, same sheet, same tick, same
  "postpone", same edit, whatever produced it.
- Every row says **who** (contact) and **where from** (an event, a workflow
  step, a rule), when it has one.
- Actions the user writes can be about a contact and/or an event. An action
  written from a one-person event is about that event's attendee by default
  (fixes the remark above).
- Actions about a contact land in that contact's history when ticked, and
  show on their contact page (open ones, future ones included).
- Actions the app works out (workflow steps, event checklist steps, later
  the other rules) can be postponed, renamed or removed for one person/event
  without touching the workflow or event type.

## Non-goals

- A dedicated Actions screen with filters (decided: not now; Today, the
  contact page and the Calendar cover finding them. Add it if she still
  can't find things).
- A Today display setting (flat sorted list vs groups): a later idea.
- **Catch up** (people not contacted in a while, with Not now): stays a
  separate suggestions section on Today, outside actions (decided
  2026-12-04). They are suggestions, not things she owes.
- Priorities, tags, subtasks, lists.
- Turning workflows into stored per-person actions (rejected approach B).

## Anti-goals

- Two rows that look alike but behave differently.
- An edit on one person's step silently changing the workflow for everyone,
  or a workflow edit wiping a correction she made for one person.
- Losing an existing reminder, task or follow-up in the move.

## Approaches considered

- **A. One stored action for what the user writes, per-instance corrections
  for what the app works out** — picked. Reminders, tasks and follow-ups
  become rows of one table with an optional contact and event; workflow and
  checklist steps stay computed, and a postpone/rename/remove is stored as a
  correction for that person (or event). Editing a workflow still reaches
  everyone not corrected. Two mechanisms behind one row.
- **B. Store every action**, workflow steps created as rows when they become
  current. One model, easy filters; but a rewrite of workflow progress, a
  heavy migration, and workflow edits no longer reach existing rows.
  Rejected: risk and cost.
- **C. Visual unification only** (names, one row, origin line). Rejected:
  workflow steps still couldn't be postponed or edited.

## How it works

### Today

Sections kept (she wants to find things by group), one row style everywhere:

```
EVENTS TO PREPARE
  Atelier — 12 déc.
    ○ Rappel (la veille)                 from: Atelier · checklist
PEOPLE TO FOLLOW UP
  Cécile Marle
    ○ Envoyer le guide de l'atelier      from: Mentorat · 10 nov.
    ○ Point formation                    from: Onboarding · étape 3
    ○ Renouveler son LRP                 from: LRP · 15 déc.
FOR ME
    ○ Commander des flyers
```

- **People to follow up** holds every action about a contact: workflow step,
  actions she wrote about them (old reminders, follow-ups from an event with
  them), renewals, invitation follow-ups, what's next. Grouped by person as
  today.
- **For me** (was **Tasks**) holds actions about no one.
- The origin line: event and its day; workflow and step; the rule's name;
  "From Pauline" for a sent one. None for one she wrote about no event.
- Every row: tick; open (the action's page/sheet); a postpone shortcut.

### One sheet

Title, day (with time, alert, repeat, note as tasks have today), **About**
(a contact, optional) and, when written from an event, the event (shown, not
editable). On a one-person event the contact defaults to the attendee.
**About** is offered wherever an action is added: from Today and the
Calendar it starts empty (pick a contact with the existing people picker, or
none); from a contact's page it is that contact (asked 2026-12-04, PR 2). "For
Julie" (#596) stays as is.

For a computed action (workflow or checklist step) the same sheet opens with
title and day editable; time/repeat/contact are not offered (the step owns
them). Saving stores a correction. "Remove" on it means **skip** (workflow
step: move to the next step, no history entry; checklist step: hidden on that
event).

### Postpone

Same choices everywhere (Tomorrow, In 3 days, Next week, Pick a day; the
task's 15 min / 1 h ones stay for timed actions). On a workflow step it moves
that step only; the next steps already count from the day it's ticked.

### Ticking

Same gesture, consequences unchanged behind it: an action about a contact
writes a history entry (as reminders do) and counts as contact; a workflow
step moves the person on; a checklist step ticks on the event. Unticking an
action about a contact removes its history entry (tasks have undo; reminders
didn't).

A ticked action stays, struck through, as tasks do today (reminders used to
vanish): the contact page shows the open ones; done ones are in the history.

### Contact page

"Next step" becomes the person's **actions**: the current workflow step plus
every open action about them, future ones included, each with the same row
and sheet. "Add a reminder" becomes "Add an action".

## Data

- `task` gains `person_id` (nullable, FK to the owner's person, on delete
  cascade, as reminders). `event_id`, `from_name` stay.
- Existing reminders are **copied** once to `task` (text → title, due_on,
  repeat columns, person_id); nothing is lost (my call). The `reminder` rows
  are not deleted, so the Migration guard stays happy; a phone still on the
  old build would keep its own reminder list out of sync until updated,
  accepted with two users (memory "Two users only"), both update together. The `reminder` table and
  `complete_reminder` stay unused for a release, dropped in a later PR
  (`breaking-migration` label), per AGENTS.md.
- Server code reading reminders must read tasks with a person instead: the
  daily summary push and its counts, `due_people_count`, undo tick,
  last-contact (`last_contact_on`), log-with-reminder (the Log sheet's Remind
  me becomes "add an action"). Listed by file in
  `supabase/migrations/*reminder*`, `*daily_summary*`, `*undo_tick*`,
  `*event_invitations*`, `*whats_next*`, `*loyalty_renewal*`.
- Ticking an action about a contact goes through a function (history entry +
  done in one transaction, like `complete_reminder` and `complete_task`).
- Corrections for computed actions:
  - Workflow step: per person, for the **current** step only: a due day and
    a label that win over the computed ones, cleared when the step changes.
    Skip moves the position on.
  - Checklist step: per (event, step): due day, label, skipped.
  - Storage shape left to the builder (columns on `person`, or a small
    owner-only table).
- An action written from an event (`event_id`) on a one-person event gets
  `person_id` = the attendee; existing follow-ups are backfilled the same way.
- RLS/grants per docs/architecture.md; pgTAP for each function and the
  reminder migration (counts before/after, repeat kept, history unchanged).

## Constraints

- Released app: two users (memory "Two users only"); still, migrations stay
  additive and the reminder table is dropped only in a later PR.
- Copy: new keys for changed meaning; EN "task", FR "action" in the
  descriptions for Weblate; informal register.
- Figma (FigCraft) mock of the row with its origin line, the contact page's
  actions, and the sheet for a computed action, before coding the UI.
- Pushes: a timed action about a contact pushes like a task.

## Calls made while reviewing (check them)

- **Copy:** French changes come from Weblate. Keys keep their names where the
  English meaning doesn't change; their descriptions say "action" for French
  and the French text is edited in Weblate. The event report's block stays
  **To do / À faire** (#599).
- **Contact page** shows every action about that person, computed ones
  included (step, renewal, invitation follow-up, what's next, checklist steps
  of their one-person events): the same per-person list as Today, without the
  "due" filter for what has a day.
- **Actions about no contact**, including follow-ups from a group event and
  tasks sent by a mentor, go in **For me**, with their origin line ("Atelier ·
  12 déc.", "From Pauline").
- **Postponing rule-based actions (PR 4):** a renewal moves this occurrence
  only (the LRP schedule doesn't change); an invitation follow-up rewrites its
  follow-up day; "what's next" (no day of its own) is hidden until the day
  picked. Stored as corrections like PR 3's where no column exists.
- **Untick** of an action about a contact removes the history entry that tick
  wrote: the entry links to the task (new nullable `activity.task_id`).

## Order (separate PRs)

1. Naming and one row with the origin line (UI only; "Tasks" → "For me").
2. Reminders and follow-ups become actions with a contact: `task.person_id`,
   migration of reminders, server functions switched, contact page, follow-up
   about the attendee, ticking writes history. Fixes the remark.
3. Postpone, rename and skip on workflow steps and checklist steps.
4. The same on renewals, invitation follow-ups and what's next (each has a
   date of its own already; postpone moves it).
5. Later: drop `reminder` (`breaking-migration`).

## Left to the builder

- Storage of corrections; function names; how the origin line is worded per
  kind (settled in Figma).
- Whether undo of a history-writing tick reuses `undo_tick`.
- How the Calendar shows actions about a contact (it shows tasks on their
  days today; keep that, add the contact on the row).
