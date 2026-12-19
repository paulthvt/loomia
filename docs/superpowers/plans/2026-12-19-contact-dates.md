# Dates on a contact — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Yearly dates on a contact (birthday or a named date), with an optional reminder on Today ahead of each, shown in the Calendar on their day.

**Architecture:** New `person_date` table, embedded in the person select (`person_date(...)` next to `person_tag(tag_id)`), so every screen that has people has their dates. Occurrence and due logic exist twice, SQL (`person_date_on`, daily summary) and Dart (`dateReminder`), pinned to the same cases, as the LRP renewal. Today gets a `DueDate` kind; the Calendar computes occurrences client-side.

**Tech Stack:** Flutter, Riverpod, Supabase (Postgres, pgTAP), `material_ui`.

**Spec:** `docs/superpowers/specs/2026-12-19-contact-dates-design.md`

## Global Constraints

- Two PRs: **PR 1** = Tasks 0–6 (data, contact page, Today). **PR 2** = Tasks 7–9 (Calendar). One issue for both; PR 2 branches off `main` after PR 1 merges, `Closes #670` only on PR 2, PR 1 says `Part of #670`.
- Migration additive only; RLS + owner policies + `revoke all … from anon, authenticated` + explicit grants in the same migration; `schema_rls_test.sql` passes.
- Reminder choices exactly: none (`null`), on the day (`0`), 3 days before (`3`, default), a week before (`7`).
- 29 February falls on 28 February in non-leap years, everywhere.
- Never late: the day after an occurrence, the date points to next year's.
- Dates are **not** fed to `dueOn` / `PeopleAhead`: the Calendar shows the date itself only.
- Copy: English only in `app_en.arb`, each key with a description, informal; no sales wording.
- No hard-coded colours/spacing/radii; accent via `DateChip` / `colorScheme`; `FilledButton.tonal` needs `style: AppTheme.tonal(context)`.
- Pickers: Cupertino on iOS, Material elsewhere (follow `lib/core/ui/pick_day.dart`).
- Before claiming done: `dart format .`, `flutter analyze` = "No issues found!", `flutter test`, `supabase test db`; French render of touched screens. Goldens only through CI.
- GitHub writes: `GH_TOKEN=$(gh auth token --user paulthvt)`; push over HTTPS.

## Review Focus

1. **Dec/Jan rollover**: a 2 January birthday, 7 days ahead, is due on 28 December and stays checked after Done until 3 January. Pinned in Task 1 and Task 2.
2. **Editing a date after Done or Later**: moving the day/month must make the new occurrence remind again, and a pending Later must not hide it. Update clears `later_until`, keeps `checked_for` (it no longer matches). Pinned in Task 1 (`update clears later`) and Task 3.
3. **Year in the future or the current year** on a birthday: no "turns 0" / negative age. `yearsAt` returns null below 1; the sheet refuses a year after the current one. Task 2, Task 4.
4. **Two devices tick the same occurrence**: one history entry. Task 1.
5. **Date deleted, or contact deleted, while its Undo snackbar is up**: Undo refused cleanly ("can't undo" path), no crash. Task 1 (`undo refused when the date is gone`).

---

### Task 0: Issue, branch, mockups

**Files:** none in code.

- [ ] **Step 1:** Create the issue on `paulthvt/loomia` ("Dates on a contact: birthdays and yearly reminders"), body linking the spec, add to project board 2.
- [ ] **Step 2:** `git switch -c feature/670-contact-dates` from local `main` (holds the spec commit 6585f94a), then `git branch -f main origin/main` so `main` matches the remote. Add the issue number to the spec's `Issue:` line; commit `docs: link contact dates issue`.
- [ ] **Step 3:** Mock in figcraft, file `spz2vsSK8gbt1Ok2rW1sdQ`, page "04 — Screens (Light)", section "Contact dates — #670": Info rows with a date and Add a date; the add/edit sheet (kind, date, optional year, reminder); the Today card (DateChip, Message, Done, Later); Calendar item in mobile day list, month cell, desktop week column. Clone existing frames (e.g. Today mobile 430:13590).
- [ ] **Step 4:** **Stop: user reviews mockups.** Apply feedback before Task 4.

### Task 1: Migration and pgTAP

**Files:**
- Create: `supabase/migrations/<ts>_person_dates.sql` (`supabase migration new person_dates`)
- Create: `supabase/tests/person_dates_test.sql`

**Interfaces — Produces:**
- Table `public.person_date`: `id uuid pk default gen_random_uuid()`, `owner_id uuid not null default auth.uid() references auth.users on delete cascade`, `person_id uuid not null`, FK `(person_id, owner_id) references public.person (id, owner_id) on delete cascade` + index (as `task_person`), `kind text not null check (kind in ('birthday','custom'))`, `label text` with `check ((kind = 'custom') = (label is not null and length(trim(label)) > 0))`, `month smallint not null check (month between 1 and 12)`, `day smallint not null`, check day valid for month with February up to 29, `year smallint check (year between 1900 and 2100)`, `remind_ahead smallint check (remind_ahead in (0, 3, 7))`, `checked_for date`, `later_until date`, `created_at`, `updated_at` + `set_updated_at` trigger. RLS and four owner policies as `message_template`. Grants: `select, insert, delete`; `update (kind, label, month, day, year, remind_ahead, later_until)`.
- Trigger `person_date_clear_later` (before update): `later_until := null` when `month` or `day` changed.
- `public.person_date_occurrence(p public.person_date, p_year int) returns date` — Feb 29 clamp.
- `public.person_date_on(p public.person_date, p_on date) returns date` — this year's occurrence if `>= p_on` else next year's; returned when `remind_ahead is not null`, `p_on >= occurrence - remind_ahead`, `checked_for is distinct from occurrence`, `later_until is null or p_on >= later_until`; null otherwise.
- `public.check_person_date(p_date uuid, p_occurrence date, p_on date, p_text text) returns public.person` — as `check_loyalty` (`20261205142834_rule_later.sql`): locks the date row, same occurrence again returns the person unchanged, else inserts `activity (person_id, kind 'reminder', text, happened_on p_on)` and sets `checked_for = p_occurrence, later_until = null`.
- `public.undo_check_person_date(p_date uuid, p_occurrence date, p_previous date, p_updated_at timestamptz) returns public.person` — as `undo_loyalty_check` (`20261024202500_undo_tick.sql`): the `reminder` entry whose `created_at = p_updated_at` for that person; refuses (`P0002`) when the row is gone, its `updated_at` differs or `checked_for` isn't `p_occurrence`; deletes the entry, sets `checked_for = p_previous`.
- `public.due_people_count` replaced: the body from `20261205142834_rule_later.sql` plus `or exists (select 1 from public.person_date d where d.person_id = p.id and d.owner_id = p_owner and public.person_date_on(d, p_on) is not null)`. Same signature, grants unchanged.
- All functions `security invoker set search_path = ''`; `revoke execute … from public, anon`, `grant execute … to authenticated`.

- [ ] **Step 1: Write `person_dates_test.sql`** (pgTAP, set up users/persons as `loyalty_renewal_test.sql`). Cases, each asserting `person_date_on` result unless noted:
  - 12 Mar, ahead 3: `2027-03-08` null, `2027-03-09` → `2027-03-12`, `2027-03-12` → `2027-03-12`, `2027-03-13` null.
  - ahead 0: due only on the day. ahead null: null on the day.
  - rollover: 2 Jan, ahead 7, on `2026-12-26` → `2027-01-02`.
  - 29 Feb, ahead 0: on `2027-02-28` → `2027-02-28`; on `2028-02-29` → `2028-02-29`.
  - checked: after `check_person_date` for `2027-03-12`, null on `2027-03-10`; next year's due on `2028-03-09`.
  - later: `later_until = 2027-03-11` → null on `2027-03-10`, due on `2027-03-11`; Done clears it.
  - `update clears later`: change `day` → `later_until` is null.
  - check twice: one `reminder` activity.
  - undo restores `checked_for` and removes the entry; undo refused after an update of the row; `undo refused when the date is gone` (deleted row).
  - another owner: can't select/insert/update the date, `check_person_date` raises.
  - constraints: custom without label, birthday with label, 30 Feb, `remind_ahead = 5` all rejected.
  - `due_people_count` counts a person whose only due item is a date, once.
- [ ] **Step 2:** `supabase test db` — Expected: FAIL (relation `person_date` does not exist).
- [ ] **Step 3:** Write the migration as above, header comment saying it's additive and safe for the released app.
- [ ] **Step 4:** `supabase db reset && supabase test db` — Expected: all pass, `schema_rls_test.sql` included.
- [ ] **Step 5:** Commit `feat(db): dates on a contact`.

### Task 2: Domain

**Files:**
- Create: `lib/features/contacts/domain/person_date.dart`
- Test: `test/features/contacts/domain/person_date_test.dart`

**Interfaces — Produces:**
```dart
enum DateKind { birthday, custom }
const List<int?> remindAheadChoices = [null, 0, 3, 7];
const int defaultRemindAhead = 3;

class PersonDate {
  const PersonDate({required this.id, required this.kind, this.label,
    required this.month, required this.day, this.year, this.remindAhead,
    this.checkedFor, this.laterUntil, required this.updatedAt});
  final String id; final DateKind kind; final String? label;
  final int month; final int day; final int? year; final int? remindAhead;
  final DateTime? checkedFor; final DateTime? laterUntil;
  final String updatedAt; // raw, for undo
}

typedef PersonDateDraft = ({DateKind kind, String? label, int month, int day, int? year, int? remindAhead});

DateTime occurrenceIn(PersonDate date, int year);          // Feb 29 clamp
DateTime nextOccurrence(PersonDate date, DateTime from);   // on or after from
DateTime? dateReminder(PersonDate date, DateTime today);   // Dart copy of person_date_on
int? yearsAt(PersonDate date, DateTime occurrence);        // null without year or < 1
```
All days local midnight.

- [ ] **Step 1:** Tests: the same cases as Task 1's `person_date_on` list (doc comment says `person_dates_test.sql` pins them, as `loyalty_renewal.dart`), plus `occurrenceIn` clamp, `nextOccurrence` on the day returns the day, `yearsAt` (born 1986, 2026 occurrence → 40; year 2026 → null; year 2027 → null; no year → null).
- [ ] **Step 2:** `flutter test test/features/contacts/domain/person_date_test.dart` — FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Same command — PASS.
- [ ] **Step 5:** Commit `feat(contacts): yearly date domain`.

### Task 3: Repository and controller

**Files:**
- Modify: `lib/features/contacts/domain/person.dart` (field `final List<PersonDate> dates`, default `const []`, in `copyWith`)
- Modify: `lib/features/contacts/data/people_repository.dart` (`_columns` adds `person_date(id, kind, label, month, day, year, remind_ahead, checked_for, later_until, updated_at)`; `personFromRow` maps them, ordered by month then day)
- Modify: `lib/features/contacts/presentation/people_controller.dart`
- Test: `test/features/contacts/data/people_repository_test.dart` (row mapping), controller test next to existing ones

**Interfaces — Produces:**
- Repository: `Future<Person> addDate(String personId, PersonDateDraft draft)`, `Future<Person> updateDate(String personId, String dateId, PersonDateDraft draft)`, `Future<Person> deleteDate(String personId, String dateId)`, `Future<Person> laterDate(String personId, String dateId, DateTime day)` — each writes `person_date` then returns `from('person').select(_columns).eq('id', personId).single()`; `Future<Person> checkDate(String dateId, DateTime occurrence, DateTime on, String text)` (rpc `check_person_date`), `Future<Person> undoDateCheck(String dateId, DateTime occurrence, DateTime? previous, DateTime? previousLater, String updatedAt)` (rpc `undo_check_person_date(p_date, p_occurrence, p_previous, p_previous_later, p_updated_at)`, through `_undo`). All in `guardPeople`.
- Controller (`PeopleController`): `addDate(Person, PersonDateDraft)`, `updateDate(Person, String dateId, PersonDateDraft)`, `deleteDate(Person, String dateId)`, `laterDate(Person, PersonDate, DateTime day)`, `Future<Person> checkDate(Person, PersonDate, DateTime occurrence, DateTime on, String text)`, `undoDateCheck(Person before, Person after, PersonDate date, DateTime occurrence)` — each `_replace`s the person, as `checkLoyalty`/`undoLoyaltyCheck`.

- [ ] **Step 1:** Tests: `personFromRow` with two `person_date` rows (birthday with year, custom without) maps every field and sorts by month/day; with no key → empty list. Controller: `checkDate` replaces the person in state (fake repository as existing controller tests).
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run — PASS. Commit `feat(contacts): load and write a contact's dates`.

### Task 4: Contact page — rows and sheet

**Files:**
- Create: `lib/features/contacts/presentation/date_sheet.dart`
- Modify: `lib/features/contacts/presentation/contact_details.dart` (Info section: date rows after Bio, then **Add a date**), `contact_page.dart` (wire `onAddDate` / `onEditDate`)
- Modify: `lib/l10n/app_en.arb`, previews in `contacts_preview.dart`
- Test: `test/features/contacts/presentation/date_sheet_test.dart`, `contact_details_test.dart`

**Interfaces — Produces:** `Future<DateSheetResult?> showDateSheet(BuildContext context, {PersonDate? editing})`, null on cancel; `sealed class DateSheetResult` → `DateSaved(PersonDateDraft draft)` / `DateDeleted()` (edit only). `String dateName(AppLocalizations l10n, PersonDate date)` (Birthday or label) and `String dateLine(AppLocalizations l10n, PersonDate date, DateTime today)` ("12 March · turns 41" / "15 June · 15 years") in `people_copy.dart`, reused by Today and Calendar.

Copy (keys builder's names, English exact): "Add a date", "Birthday", "Name it" (custom label hint, e.g. "Wedding"), "Date", "Year (optional)", "Reminder", "No reminder", "On the day", "3 days before", "A week before", "turns {age}", "{count, plural, one{1 year} other{{count} years}}", "Delete this date?".

Layout per approved mockups (Task 0). Kind = two choice chips (Birthday · Other) with the label field shown for Other; day+month picker; year field digits only, ≤ current year; reminder chips, default 3 days before; Save disabled while Other has a blank label.

- [ ] **Step 1:** Widget tests: new sheet defaults to Birthday and "3 days before"; Other with blank label disables Save; year after this year shows an error and disables Save; saving returns the draft with the chosen values; edit shows Delete, which confirms then returns `DateDeleted`. Contact details: a person with a birthday 12 March 1986 shows "Birthday" and "12 March · turns 41" (today 2026-12-19, next occurrence 2027); Add a date row present with no dates.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement; previews for the sheet and Info with dates.
- [ ] **Step 4:** Run — PASS. `flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`, open the contact and sheet PNGs in `build/review/goldens_fr/`: no overflow or clipping.
- [ ] **Step 5:** Commit `feat(contacts): dates in a contact's info`.

### Task 5: Today

**Files:**
- Modify: `lib/features/today/domain/due.dart` (`DueDate`, `dueToday`, `_rank`, `_compare`)
- Modify: `lib/features/today/presentation/today_page.dart` (tick, undo, Later, row actions, text)
- Modify: `today_preview.dart`, `app_en.arb`
- Test: `test/features/today/domain/due_test.dart`, `test/features/today/presentation/today_page_test.dart`

**Interfaces — Produces:**
```dart
final class DueDate extends Due {
  const DueDate(super.person, this.date, this.occurrence);
  final PersonDate date; final DateTime occurrence;
  // day: occurrence - remindAhead, or laterUntil when later than that
  // key: 'date:${date.id}'
}
String dateReminderText(AppLocalizations l10n, Person person, PersonDate date, DateTime occurrence, DateTime today);
```
`dueToday` adds `DueDate` for each `dateReminder(date, today)`; `_rank` puts it at 1 with `DueLoyalty` (shift the rest), `_compare` breaks a tie by occurrence. **`dueOn` unchanged.**

Row (per revised mockup, frame 3): one `DateChip` whose text carries the age/years when known — "Birthday in 2 days · turns 41", "Birthday today", "Wedding tomorrow · 15 years" — no separate muted line; actions on one line: `messageButton(context, onPressed: () => showMessageSheet(context, person))`, then **Mark as done** as a `TextButton` (`actionMarkAsDone`, as step rows with a message), then Later as an icon-only button (tooltip "Later") opening `pickLater(last: occurrence)`. The action row spans the full card width under the avatar (date rows only; other rows unchanged, their rework is #671). Done → `people.checkDate(...)` with `dateReminderText` as the history text; snackbar "Done for {name}" with Undo → `undoDateCheck`. Copy keys with descriptions; plural for days.

- [ ] **Step 1:** Domain tests: `dueToday` on 2027-03-10 includes `DueDate` for a 12 Mar ahead-3 date with `occurrence 2027-03-12` and `day 2027-03-09`; excluded when checked; `dueOn(…, 2027-03-09, …)` contains **no** `DueDate`. Widget tests: the row shows "Birthday in 2 days"; Message opens the message sheet; Done calls `checkDate` with the occurrence and shows the snackbar with Undo; Later calls `laterDate`.
- [ ] **Step 2:** Run — FAIL.
- [ ] **Step 3:** Implement; add a date row to the Today preview.
- [ ] **Step 4:** Run — PASS. French render of Today: chip and buttons fit.
- [ ] **Step 5:** Commit `feat(today): a contact's date reminds ahead`.

### Task 6: PR 1

- [ ] **Step 1:** `dart format .`, `flutter analyze` (No issues found!), `flutter test`, `supabase test db` — all green.
- [ ] **Step 2:** `graphify update .`
- [ ] **Step 3:** Push, open PR from template: Ticket `Part of #670`; **Database**: additive (new table, functions, `due_people_count` same signature), `supabase db push` at merge by the Release workflow, safe for the released app (old builds don't select `person_date`; their daily summary counts people with a due date), no Edge Function deploy. Regenerate goldens through CI (README → Golden tests).
- [ ] **Step 4:** Report to the user: safe for the released app, no Edge Function deploy.

### Task 7: Calendar domain (PR 2, branch off updated `main`)

**Files:**
- Create: `lib/features/calendar/domain/dates_on.dart`
- Test: `test/features/calendar/domain/dates_on_test.dart`

**Interfaces — Produces:**
```dart
typedef DayDate = ({Person person, PersonDate date});
List<DayDate> datesOn(List<Person> people, DateTime day); // by searchKey(name)
```
Every date whose `occurrenceIn(date, day.year) == day`, with or without reminder, past days included.

- [ ] **Step 1:** Tests: 12 Mar shows on 2027-03-12 and 2020-03-12; 29 Feb shows on 2027-02-28 only and on 2028-02-29 only (not 2028-02-28); a date with `remindAhead == null` still shows; sorted by name.
- [ ] **Step 2–4:** FAIL, implement, PASS. Commit `feat(calendar): dates on a day`.

### Task 8: Calendar UI, every layout

**Files:**
- Create: `lib/features/calendar/presentation/date_row.dart` (`CalendarDateRow` for lists, `CalendarDateChip` for month/week cells)
- Modify: `calendar_page.dart` (`DaySection`: dates first, all-day), `month_grid.dart` (a day with a date gets an accent mark alongside the existing dots, per mockup), `desktop_calendar.dart` (`_MonthCell` chips before tasks, `_DayColumn` all-day strip), `calendar_preview.dart`
- Test: `test/features/calendar/presentation/calendar_dates_test.dart`

Both widgets: accent per `DateChip`, text `dateName` + person name + age/years from `dateLine`'s logic; tap → `context.goNamed(Routes.contactName, pathParameters: {'id': person.id})` (as people rows). Dates come from the people already watched by the Calendar.

- [ ] **Step 1:** Widget tests on mobile and desktop sizes: day with Marie's birthday shows "Birthday · Marie Dupont" in the day section; desktop month cell and week column show the chip; tap opens the contact route; month grid marks the day; no person row for the reminder day (3 days before).
- [ ] **Step 2–4:** FAIL, implement, PASS. French render of calendar screens: no clipping in month cells.
- [ ] **Step 5:** Commit `feat(calendar): a contact's dates on their day`.

### Task 9: PR 2

- [ ] Same checks as Task 6 Step 1–2; PR with `Closes #670`, no Database section change (none), goldens through CI.
