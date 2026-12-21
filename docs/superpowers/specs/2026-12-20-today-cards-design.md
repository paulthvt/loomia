# Today people cards: one shape for every card, stage on the avatar (#671)

## Why

The Today people list mixes several card shapes. Some cards have a check ring,
others a "Mark as done" or "Followed up" button. Some have a row of 2 to 4 text
buttons, one has a full-width footer, and a stage chip after the name wraps
unevenly. The list reads as messy, and "done" looks different from card to card.
#670 added the date card with a full-width footer and moved the rework of every
other card here.

Success: every people card on Today has the same shape and the same place for
"done", "more" and the one helping action. The name line is clean. In French
(the longest language) nothing wraps unevenly.

## Goals

- One rule for every people card: [⋯][ring] at the top right, the helping
  action (if any) under the text.
- "Done" is always the ring, never a text button.
- The stage (Prospect / Customer / Team) moves from a text chip after the name
  to a small icon badge on the avatar, on Today, the Calendar's People block
  and the Contacts list.
- More breathing room in the card.

## Non-goals

- No change to what each action does (writes, undo, history entries, snackbars).
- No backend change, no migration.
- A sheet of quick choices for Later ("Tomorrow / Next week / …") is a separate
  issue. Later keeps today's date picker.
- The Tasks section (tasks with no person, the clipboard icon instead of an
  avatar) keeps its ring and gets no ⋯ menu. It only gets the new padding,
  because it shares `ActionItem`.
- The contact page keeps its stage text chip: its avatar's bottom-right corner
  holds the camera badge. (Its next-step cards do get the new card shape,
  see below.)

## Anti-goals

- The badge must not read as a rank or achievement badge (AGENTS.md: no rank
  badges). It is neutral (surface, muted icon), never coloured per stage, never
  a medal/star/level.
- No letters in the badge: "C" means Customer and Client in English, and other
  languages clash too.

## Constraints

- Theme tokens only (`AppSpacing`, `AppRadii`, `LoomiaColors`); no
  hard-coded sizes in widgets. `FilledButton.tonal` takes
  `style: AppTheme.tonal(context)`.
- Touch targets at least 44 px for ⋯ and the ring.
- Material everywhere (menus too); the date picker stays Cupertino on iOS.
- Goldens regenerated through CI only; French previews checked
  (`--dart-define=GOLDEN_LOCALE=fr`).
- New copy in `app_en.arb` only, with descriptions.

## Approaches considered

- **A: full-width row of buttons under every card.** Rejected: done looked
  different per card (ring on one, "Mark as done"/"Followed up" buttons on
  others), and the × placement was odd.
- **B: one primary full-width button + ⋯ menu.** It was consistent, but the big
  button made the cards dense.
- **C:** rejected outright.
- **D: ring as the only done, clock for Later.** The ring and the clock sat too
  close together (4 px).
- **E (picked): B's menu + D's ring.** At the top right, [⋯][ring]. Under the
  text, only the helping action, as a natural-width tonal button. More padding.
  It takes the consistency of D and the calm of B.
- For the stage: a colored avatar border was too implicit, and letters clash
  across languages. **Picked: an icon badge** at the avatar's bottom right.

Figma: section "Today cards — #671" (64960) on page "04 — Screens (Light)". E:
mobile 69559 / FR 69876, desktop 70193, menu open 70506. E with badges: 70585 /
FR 70903. Contacts with badges 71539. Prospect icon options 71769 (sprout
picked). Badge component 70584.

## The design

### Card layout (`ActionItem`)

- Padding: vertical `AppSpacing.lg` (24), horizontal `AppSpacing.md` (16),
  for every `ActionItem`.
- Top right, aligned to the top of the text (not centred on the card):
  [⋯][ring], each in a 44 px slot, 8 px (`AppSpacing.sm`) between them.
  - **ring**: `TickRing`, the card's done. Its tooltip / semantics label says
    what it does (see the table).
  - **⋯**: a Material popup menu (`PopupMenuButton`, as in
    `contact_details.dart`), tooltip "More". It holds the card's secondary
    choices. A card with no secondary choice shows no ⋯. The ring keeps its
    spot, so rings line up down the list.
- Under the text: the helping action(s) as natural-width
  `FilledButton.tonal`, 12 px (`AppSpacing.ms`) above them. No full-width
  footer row any more: `ActionItem.footer` and `ActionItem.actions` give way
  to a `helper` list (or similar) plus a `menu` list. `actions` stays where
  other screens use it (sheets, the contact page) if removing it there is
  out of scope; the builder decides by its callers.
- Name line: the name alone (no stage chip). `ActionItem.tag` stays for the
  task repeat icon.

### Every Today people card

| Card | Ring (done) and its label | Helper under the text | ⋯ menu |
| --- | --- | --- | --- |
| Step | tick, "Mark as done: <step>" | — | Later |
| Step with a message template | tick | Message | Later |
| Event step (Plan) | tick | Plan (and Message if it has a template) | Later |
| LRP renewal | tick, "Mark as done" | — | Later |
| Date (#670) | tick, "Mark as done" | Message | Later |
| Invitation follow-up | Followed up, "Followed up" | Going | Later, Remove |
| What comes next (DueNext) | none (nothing to tick); the card opens what's next | — | Later |
| Task about someone | tick | — | none (no Later on Today) |
| Catch up | Add to history: opens the history sheet, "Add to history" | — | Not now |

- "Later" opens `pickLater` as it does today (same `last` limits). It is the
  existing "Later" copy; the menu row may add "…" only if it becomes a new key.
- Catch up's "Not now" keeps its behaviour exactly: out for a month, the
  snackbar with Undo. Swiping the row and the folded summary's "Not now"
  stay. (No date picker: `catch_up_dismissed_on` stores the dismissal day and
  the month is derived from it. A picked day would need a migration. Out of
  scope.)
- Event step ring: today an event step offers Plan and Later, with no tick. The
  E mockup gives it the ring. It ticks the step like any other step. This is
  already wired: `onResolve: () => widget.onTick(due)` is set on every step
  card and hidden only because `actions` is set, `_tick` calls
  `completeStep`, and `complete_step` has no check against event steps. A
  person ticked past an event step is no longer moved by `mark_event_done`
  later; that is what "done" means here.
- Catch up's ring (my call): a tap opens the history sheet, as the "Add to
  history" button does today. The ring does not fill. After a save the row
  leaves the way it does today, because the person is no longer due for a
  catch-up. Cancelling the sheet leaves it as it was. So `ActionItem` gets
  a ring callback that does not set `resolved`.
- A card with ⋯ and no ring (What comes next), my call: ⋯ keeps its spot and
  the ring's 44 px slot stays empty, so the ⋯ buttons line up down the list.
- Busy state: while a card's write is in flight, the ring, the helper and the
  ⋯ entries are disabled, as the buttons are today.

### Stage badge

- A small circle at the avatar's bottom right, overlapping it. It's 18 px for
  the 40 px row avatar, with a 12 px icon in muted colour on the surface, and
  a ring in the card colour separates it from the avatar. Sizes come from
  tokens or `AvatarSize`, not literals in widgets.
- Icons: **Prospect = sprout** (`Icons.eco_outlined` or the closest Material
  sprout), **Customer = shopping bag** (`Icons.shopping_bag_outlined`),
  **Team = group** (`Icons.group_outlined`). The builder picks the closest
  Material glyphs to the mockup.
- `core/ui` must not import `features/contacts`. So the avatar takes a
  generic badge (an icon and a label), and the contacts feature maps
  `Stage` to the icon in one helper next to `stageLabel`.
- Tooltip on the badge: long press on touch, hover on desktop, showing the
  stage label ("Customer").
- Screen readers: the avatar reads "Marie Dupont, Customer".
- Where it shows: every Today people card, the Calendar People block rows
  (`people_block.dart`), and the Contacts list rows (`contact_list.dart`,
  which drops its trailing stage chip). It doesn't show on: the contact page
  (it keeps its text chip), the people picker (keeps its stage subtitle), or
  the Tasks section (no person).
- The Contacts filter chips Prospects / Customers / Team get the same icons
  (`stage_filter.dart`, also used by the people picker), so the icons are
  learnt where they are named.

### The contact page's next step (decided: in scope)

`next_step_section.dart` uses the same rules, so a step looks the same on
Today and on the contact page:

- **Step card** (`_step`): the ring is done. Under the text are Message (with
  a template) and Plan (on an event step), as on Today. The ⋯ menu holds
  Later, which uses the page's existing `onLater` and is offered on plain
  steps too, as on Today. The text "Mark as done" button and the Plan/Later
  row go away, and `planButtons` with them if nothing else uses it.
- Task cards (`_task`) and the planned card (`_planned`) keep their shape
  and only get the new padding.
- The `_Panel` cards (what's next, all done, paused, nothing planned) are not
  `ActionItem`s and stay as they are.
- The contact page shows no stage badge on these cards. They show a step icon
  instead of an avatar, and the page header already has the stage chip.

### Desktop

Same card, same rules (mockup 70193). On desktop the ⋯ menu opens as a Material
menu next to the button.

## Left to the builder

- The exact `ActionItem` API (names of the helper and menu parameters), and
  whether `footer` is removed once Today stops using it (`loyalty_sheet.dart`
  uses it too).
- Exact Material glyphs, as long as they read as sprout / bag / group.
- Whether the menu tooltip "More" reuses an existing key.
- Goldens and widget tests: each Today card kind shows its ring, helper and
  menu entries. Each menu entry fires the same callback the old button did.
  The badge's semantics read "name, stage". There are no stage chips on
  Today rows.

## Follow-ups (separate issues, not here)

- A sheet of quick choices for every Later.
- French "Le LRP de Anna" should be "Le LRP d'Anna".
- Check how large the badge looks on a real phone once built, and tune the
  size there.
