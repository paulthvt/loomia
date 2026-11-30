# Follow-ups after a meeting, and tasks for a connected teammate — design

Date: 2026-11-30. Issue: [#574](https://github.com/paulthvt/loomia/issues/574)
(tester report, mentoring call on web). Part of the epic
[#67](https://github.com/paulthvt/loomia/issues/67). Builds on goal sharing
(`2026-10-31-goal-sharing-design.md`, `20261031205317_goal_sharing.sql`),
event reports (`2026-11-09-event-reports-design.md`,
`20261109211828_event_reports.sql`, `20261109212601_mentorat_defaults.sql`)
and tasks (`20261025194714_tasks.sql` and the task migrations after it).

## Intent

During a mentoring call the team lead writes what was agreed in the
report's free-text "To do" field. It is lost there: nothing reminds anyone
later. Two things should happen instead:

1. What the lead has to do after the call becomes **tasks in the lead's
   Loomia**, on Today on their day.
2. What the teammate has to do becomes **a task in the teammate's Loomia**,
   when the teammate also uses Loomia and is connected to the lead.

Point 2 needs a connection between two accounts that does not depend on
goals. Today the only link is goal sharing, and volume and level are always
shared on it: a teammate who doesn't want to share goals can't be connected.
The goal-sharing design already planned for "later items … new values in the
same set". This design turns the link into a **connection** with goals as
one thing shared over it, tasks as another, and room for more later
(workflows, possibly behind the Team plan).

Words: **lead** = the person who invites (the `mentor` in the schema),
**teammate** = the person who accepts (`member`). Neither word, nor
upline/downline, appears in the app; copy uses first names.

## Goals

- An event whose type has a report gets a **Follow-ups** block, the last
  block of its report. Each follow-up has a title, a due day, and who it's
  for: **me**, or **the attendee** when connected and receiving tasks.
- A follow-up for me is a normal task, linked to the event, shown on Today,
  in Tasks, in the event's report and in "previous report" at the next call.
- A follow-up for the attendee is created as a task **owned by the
  teammate**, shown on their Today with "From Marie". The lead gets a
  confirmation ("Added to Marie's tasks") and nothing more.
- The connection exists without any goals shared. The teammate turns each
  shared thing on or off on their Sharing page, including **Get tasks from
  Marie**.
- Everything works on Android, iOS and web, for every business model.

## Non-goals (this version)

- Tasks for a teammate from anywhere but an event (e.g. from the contact
  card). Later.
- Follow-ups on group events (no report there).
- The teammate giving tasks to the lead. Direction is lead → teammate only,
  like the invite.
- Repeat, time or alert on a follow-up at creation. A follow-up for me can
  get them afterwards from the task sheet, like any task.
- Push when a task arrives. It shows on Today on its day; a time the
  teammate adds later pushes as usual.
- Plan gating. Connecting, goals and tasks are in Personal (decided
  2026-11-30). Gating comes with the Team tier, if Team needs more.
- Parsing existing "To do" report text into tasks.
- A connected-team view, workflow sharing.

## Anti-goals

- **Watching the teammate.** The lead never sees whether a task was done,
  moved, edited or deleted, nor whether the teammate turned tasks off (the
  "For Marie" choice just isn't offered). Decided by the user: confirmation
  only.
- **Tasks the teammate didn't agree to.** Nobody gets tasks without an
  accepted invite and the switch on, and they can turn it off any time.
- **Two "task" sections on one event.** The event already has a
  **Checklist** (FR "Liste de tâches", steps from the event type). Follow-ups
  live inside the Report and are named for what they are: EN "Follow-ups",
  FR "Suites à donner". Never "Tâches".
- **Breaking the released app** (see Migrations).
- Ranking or MLM language.

## Approaches considered

- **A. Follow-ups block in the report, created as tasks** — picked. Explicit
  who and when per line, no guessing which field is "the to-do one".
- **B. Convert the lines of the "To do" field into tasks when the event
  closes.** No new UI, but field labels are user-editable and translated, a
  line has no day or owner, and editing after close duplicates or strands
  tasks. Rejected.
- **C. A "make it a task" button on each line of the field.** B with more
  taps. Dropped.
- A separate **Tasks** section next to the Checklist was considered and
  rejected by the user: confusing beside the Checklist.

## How it works

### Follow-ups on the event

Shown on events whose type has a non-empty `report_fields` (one-person
types; group types never have a report), below the report fields, under the
Report heading:

```
Report                                   Saved
  Topics covered     [ … ]
  Issues encountered [ … ]
  Other              [ … ]

  Follow-ups
    ☐ Send her the workshop guide   For me · Tue 2 Dec
    ✓ Call the supplier             For me · Mon 1 Dec
    → Pick her kit                  Marie · Fri 5 Dec
    + Add a follow-up
```

- **Add a follow-up** opens a small sheet: title, day (default: the day after
  the event, or tomorrow if that's past — my call), and **For me / For
  Marie**. The "For Marie" choice shows only when the event's attendee is the
  lead's connected contact and the teammate receives tasks. Otherwise the
  sheet has no choice and the follow-up is for me.
- Available before, during and after the call, like the report fields.
- **For me** rows are the lead's own tasks with `event_id` = this event,
  read live: tick, open (task sheet) and delete work as on any task.
- **For Marie** rows are the lead's record of what was sent: title, day,
  first name. No checkbox and no status, because nothing is known after
  sending. The lead can remove a row from the record; that does not touch
  the teammate's task. (My call: the user approved the sketch with Marie's
  row in it, and it is what the lead needs at the next call: "what we
  agreed". It shows only what the lead typed.)
- Sending: on Add, the app calls the server; success shows a snackbar
  "Added to Marie's tasks" and the row; failure (offline, or the teammate
  turned tasks off or disconnected in the meantime) shows a plain message
  and nothing is recorded. The failure message is the same for every
  reason, so the lead does not learn which.
- **Previous report** (sheet / side panel) and the report view from the
  history show the follow-ups too, read-only (own rows show done or not).
- The history row's one-line preview is unchanged.
- Deleting the event: own follow-up tasks stay as normal tasks
  (`event_id` set null — my call: deleting a meeting shouldn't delete work
  still to do); the "sent" record goes with the event. The delete warning
  for a report doesn't change.

### The Mentorat template

New accounts' Mentorat type drops "To do" / "À faire" from its default
fields (`seed_workflows` body, same parameters). Existing accounts keep
theirs: it's their data; they remove it in the type editor if they want.

### The teammate's side

- The task is a normal task: on Today on its day, in Tasks, editable,
  movable, deletable. The row and the task page show **From Marie**
  (EN), the lead's first name as it was when sent.
- It belongs only to the teammate. No link back to the lead's event or
  account (the sender's name is a snapshot, so the teammate never reads the
  lead's account and the lead leaving Loomia changes nothing).

### The connection

One connection between a lead and a teammate, as `share_link` is today:
started by the lead from a team contact's card, accepted by the teammate
with the code, ended by either side. What changes:

- The invite button and sheet say **Invite to connect** (copy, mocked in
  Figma). The code, link, expiry and refusals are unchanged.
- Shared things, each a switch the teammate controls, on the accept screen
  and on the Sharing page:

| Switch | Default on accept | Notes |
| --- | --- | --- |
| Share my goals (volume and level) | on | now switchable; off hides activity targets and progress too |
| ↳ Activity targets | on | as today, needs goals |
| ↳ Progress | off | as today, needs goals |
| About me | off | as today, independent of goals |
| Get tasks from Marie | on | new |

  Defaults: goals on keeps today's behaviour for the reason most people
  connect; tasks on because accepting an invite from your lead already says
  "I work with this person", and the switch is right there on the accept
  screen (decided with the user).
- **The lead's contact page** for a connected teammate who shares no goals
  shows the lead's own notes as when not connected, plus the existing
  connection line ("Connected with Marie" or similar, Figma) and **Stop**.
  With goals shared, unchanged.
- The lead is never told when a switch changes.

## Data and access

Crossing accounts stays function-only, as in goal sharing (#67 principle 4):
no policy on `task` is widened.

- **`share_link`** gets two columns, `shares_goals boolean not null default
  true` and `gets_tasks boolean not null default false`, updatable by the
  member only (column grants). **Not new `share_item` enum values:** the
  released app writes the whole `items` array when the teammate flips a
  switch (`SharingRepository.setItems`) and would wipe values it doesn't
  know. Columns it never writes, defaulted to today's behaviour, are safe.
  Existing links: goals on (as now), **tasks off** (decided by the user:
  they never agreed to tasks; the only connected users today are the user
  and the main tester, who turn it on themselves). New links get tasks on
  only through the new accept call, which passes the switch explicitly.
- **Accepting:** the released app calls `accept_share_invite(p_code,
  p_items)`; it keeps working and gets the defaults (goals on, tasks off:
  that build shows no tasks switch, so no consent). The new app needs to
  set `shares_goals` and `gets_tasks` at accept time in one call: a new
  function beside the old one (name left to the builder), not a changed
  signature.
- **`my_share()`** returns a fixed table; it can't gain columns with
  `create or replace`. The new app reads the two switches from a new
  function or from `share_link` directly (the member can select it).
- **`shared_goals`**: when `shares_goals` is false, plan, level and
  progress are not returned. If about me isn't shared either, it returns
  **no row**, so both the new and the released app show the lead's own
  notes. On the released build that lead sees the contact as not
  connected (Invite shows again; a new code is refused `already_sharing`).
  Accepted by the user (2026-11-30): only two people use the app, both
  update; no compatibility work for it.
- **Can I send to this attendee?** A function the lead calls with a contact
  id, returning the teammate's first name when the contact is the caller's
  linked contact, still on the team, and `gets_tasks` is on; nothing
  otherwise.
- **Sending:** a `security definer` function taking contact id, title and
  due day. It checks the same three conditions, inserts the task with
  `owner_id` = the teammate, and returns nothing that describes the
  teammate's data. Same error for every refusal.
- **`task`** gets `event_id uuid` (references the caller's `event`, on
  delete set null, owner-checked like other cross-table references) and
  `from_name text` (null for one's own tasks; written only by the sending
  function, not in the update grant).
- **The lead's "sent" record:** stored on the lead's event (e.g. a jsonb
  array of `{title, due_on, name, sent_at}`, or a small owner-only table);
  builder's call. Written by the app after the sending function succeeds, or
  by the sending function itself.
- `seed_workflows`: Mentorat default fields without "To do".

Every new table or column follows docs/architecture.md → Backend (RLS,
revoke then explicit grants, same migration); `schema_rls_test.sql` must
pass. pgTAP tests: a stranger, a contact not linked, a link with tasks off,
and a contact moved off the team all fail to send; the teammate can't write
`from_name`; the old `accept_share_invite` gives the defaults;
`shared_goals` returns no row with goals and about me off.

## Migrations and the released app

All additive: two defaulted columns on `share_link`, two nullable columns on
`task`, new functions, `shared_goals` and `seed_workflows` bodies with the
same parameters and return types. Safe for the released app:

- Old accept and old switch writes keep working and can't clear the new
  switches.
- A teammate on the released build sees no tasks switch, so their tasks
  stay off until they update and turn it on.
- A lead on the released build sees nothing new; with `shares_goals` and
  about me off, the contact looks unconnected there (accepted, see Data).

No Edge Function change (no push). The PR fills the **Database** section.

## Constraints

- No new dependency.
- English copy in `app_en.arb` only, every key described; informal
  register. The description of "Follow-ups" says it means tasks agreed during
  the meeting, to be done after it, so French lands on "Suites à donner",
  not "Tâches" (which clashes with the Checklist's "Liste de tâches").
- Layout via `context.screenSize`; the add-follow-up sheet follows the
  existing task and reminder sheets; pickers per AGENTS.md (Cupertino date on
  iOS).
- Figma mocks before code (memory: file key, section per issue): the
  follow-ups block (phone and web), the add-follow-up sheet, the accept
  screen and Sharing page with the new switches, the task row and page with
  "From Marie", the lead's contact page connected without goals, the invite
  copy.
- Check French renders of every touched preview (AGENTS.md).

## Left to the builder

- Function and column names; storage of the "sent" record.
- Whether the sending function also writes the sent record.
- Exact copy beyond the words fixed above, settled in Figma.
- How the add sheet finds the attendee (the event's single attendee's
  `personId`).
- Splitting into PRs. A natural order: (1) follow-ups for me (task.event_id,
  report block, template), usable alone; (2) connection switches
  (share_link columns, accept and Sharing page, shared_goals, invite copy);
  (3) sending to the teammate (from_name, functions, "For Marie", sent
  record).
