# Dates on a contact — design

Issue: [#670](https://github.com/paulthvt/loomia/issues/670) (two PRs, see *Order*). Builds on the LRP renewal
(`20261014195033_loyalty_renewal.sql`, `loyalty_renewal.dart`, #317) and
Later on renewals (#618, `20261205142834_rule_later.sql`), whose behaviour
the Today item copies.

## Intent

Users want to keep the dates that matter about a person (a customer's
birthday first, or any date they name) and, if they wish, be reminded every
year ahead of it, so they can send a message or suggest something. The date
is a fact about the person; the reminder is optional.

## Goals

- Any number of dates per contact. Kind: **Birthday** (offered first) or a
  name the user types ("Customer since", "Wedding"…).
- Day and month required, year optional. With a year, a birthday says the
  age they turn ("turns 40"); a named date counts the years ("Wedding ·
  15 years", "Customer since · 7 years").
- Per date, a yearly reminder: **None**, **On the day**, **3 days before**
  (default), **A week before**.
- Today shows a due date from its reminder day until the date itself, never
  late, like the LRP renewal: **Message**, **Done**, **Later**.
- The dates appear in the Calendar on their day, every year, on every
  layout (mobile day list, month grid, desktop month and week).

## Non-goals

- A push at a time of day. Only the daily summary counts them. Add when
  users ask for a precise reminder.
- Importing birthdays from the phone's contacts.
- Dates that repeat other than yearly; one-off dates (that's an action).

## Anti-goals

- Reads as a sales trick ("Birthday = sales opportunity"). Copy stays warm:
  it's about the person.
- A date that stops coming back after a Done.
- Breaking the released app.

## Approaches

| | Approach | Trade-off | Verdict |
| --- | --- | --- | --- |
| **A** | New `person_date` table, occurrences computed (SQL + Dart copy) | New table, Today kind, calendar kind | **Chosen**: the date is a fact, reminder optional, additive migration |
| B | Each date is a yearly repeating task about the contact | Nothing new server-side, but no date without a reminder, "3 days before" puts the task on the wrong calendar day, year/age lost, Done ticks the date | Rejected: works against the intent |
| C | `birthday` columns on `person`, like `loyalty_day` | Smallest, but one date only, no custom names | Rejected: free-text kinds were asked for |

## Decisions

| Question | Decision |
| --- | --- |
| Where the dates live on the contact | The **Info** section, after Bio: one row per date ("Birthday · 12 March", reminder shown as a secondary line or icon), **Add a date** at the end. Tap a row: edit sheet with Delete. |
| Add/edit sheet | Kind: Birthday chip or own name (text). Date: day + month picker, year optional. Reminder: None / On the day / 3 days before / A week before. Pickers follow the project rule (Cupertino on iOS, Material elsewhere). |
| Two birthdays | Allowed (no uniqueness); not worth a rule. |
| 29 February | Falls on 28 February in non-leap years, for the reminder, the calendar and Today. |
| Today item | `DueDate`, like `DueLoyalty`: due from `date − ahead` until the date, accent `DateChip` ("Birthday in 2 days", "Birthday today", "Wedding tomorrow"), with the person's name. |
| Message | Opens the existing message sheet (#628) for that person, templates included. Sending doesn't tick it. |
| Done | Records this year's occurrence as handled (`checked_for` = the occurrence date) and writes a `reminder` history entry with the device's text, as `check_loyalty`. Next year it comes back by itself. Same occurrence twice adds nothing. |
| Undo | *My call:* yes, as every Done on Today: `undo_check_person_date` in the same migration, staleness check on `updated_at` as `undo_loyalty_check` (`20261024202500_undo_tick.sql`); `check_person_date` returns the row. |
| Later | As LRP renewal Later (#618): `later_until`, hidden until that day, cleared by Done. Never past the date itself? Builder's call within the renewal's existing Later choices. |
| Daily summary | A due date counts its person in `due_people_count`, as a renewal does. |
| Calendar and the reminder | Only the date shows in the Calendar, on its day. The reminder is Today's alone: a person date is **not** fed to `dueOn` / `people_ahead.dart`, so no person row appears on the reminder's first day (a deliberate exception to #378's "the Calendar shows what Today will ask"). |
| Calendar | An all-day item in accent on the occurrence day, every year, for every date (with or without reminder). Tap: the contact. Shows the kind, the name, and the age or year count when known. Month cells, desktop week columns, and the mobile day section all get it. |
| Released app | Additive: new table and functions; `due_people_count` replaced with the same signature. An old build ignores the table; its daily summary just counts more people. |

## Data

One migration (`supabase migration new person_dates`), first PR:

- `person_date`: `id uuid pk`, `owner_id uuid` (default `auth.uid()`),
  `person_id uuid` → `person` on delete cascade, `kind` text check in
  (`birthday`, `custom`), `label text` (required when custom, null for
  birthday), `month smallint 1–12`, `day smallint 1–31` with a valid
  month/day check (29 Feb allowed), `year smallint` nullable, `remind_ahead
  smallint` nullable (null = no reminder; 0, 3, 7), `checked_for date`,
  `later_until date`, `created_at`, `updated_at`.
- RLS enabled, owner policies, `revoke all … from anon, authenticated`,
  explicit grants, all in the same migration. `schema_rls_test.sql` passes.
- `person_date_on(person_date, p_on date) returns date`: the occurrence to
  remind about on `p_on` (this year's, or next year's once passed, Feb 29
  clamp), due from `occurrence − remind_ahead`, not checked, past
  `later_until`. Null otherwise. Mirrors `loyalty_renewal_on`.
- `check_person_date(p_date uuid, p_occurrence date, p_on date, p_text text)`
  mirrors `check_loyalty`.
- `due_people_count` replaced to include due dates. Use the latest
  definition in the migrations, not the first one found.
- `undo_check_person_date`: removes the entry, restores `checked_for` and `later_until`; refused if the row changed since.
- pgTAP `supabase/tests/person_dates_test.sql`: due window, on-the-day,
  no-reminder never due, year rollover (Dec date seen in late Dec / early
  Jan), Feb 29 clamp, checked hides until next year, later hides until its
  day, check twice adds one entry, undo restores, undo refused after an edit, another owner's refused, daily summary
  count.
- A Dart copy of `person_date_on` pinned to the same cases, as
  `loyalty_renewal.dart` and `loyalty_renewal_test.sql`.

PR Database section: `supabase db push` at merge; safe for the released
app; no Edge Function deploy (the summary function calls `due_people_count`).

## Code

- `features/contacts/domain/person_date.dart`: the record, occurrence and
  due logic, age. Repository in `features/contacts/data/` (or in
  `people_repository.dart`, builder's call). Loaded with people, as
  everything Today needs.
- Contact page: rows in Info, add/edit sheet.
- Today: `DueDate` kind, its card and actions.
- Calendar (second PR): occurrences for the visible range from the loaded
  dates; one all-day row/chip widget used by the day section, month grid and
  desktop views.
- l10n: English only in `app_en.arb`, every key with a description; plurals
  for "in N days" and age. Informal register.
- Tests: domain unit tests (occurrence, clamp, rollover, due, age); widget
  tests for the sheet, Info rows, Today card, calendar item. New previews
  get goldens through CI. French render check of touched screens.

## Order

1. **PR 1**: table and functions, contact page (Info rows, sheet), Today
   item, daily summary.
2. **PR 2**: Calendar on all layouts.

Before coding, mock in Figma (figcraft, page "04 — Screens (Light)", one
section per issue): Info rows, add/edit sheet, Today card, calendar item in
month and week.

## Left to the builder

Table/function/key names, repository placement, exact copy, the exact
wording of age and year counts, icons, the calendar item's look within the accent rule (settled
in the mockups).
