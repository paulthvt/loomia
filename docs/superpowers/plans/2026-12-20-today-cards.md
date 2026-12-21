# Today People Cards (#671) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every people card on Today and every step card on the contact page
has one shape: [⋯][ring] at the top right, helping action(s) under the text.
The stage moves from a text chip to an icon badge on the avatar.

**Architecture:** `ActionItem` (`lib/core/ui/action_item.dart`) gains a
`menu` (⋯ popup), `helpers` (tonal buttons under the text) and a
non-drawing ring mode, plus a `badge` passed through to the avatar.
`LoomiaAvatar`/`PhotoAvatar`/`ContactRow` take a generic `AvatarBadge`.
The contacts feature maps `Stage` to icon and label. The callers are then
moved over one screen at a time, and the old `actions`/`footer` params
are removed once nothing uses them.

**Tech Stack:** Flutter, Riverpod, Material from
`package:material_ui/material_ui.dart`. No backend change.

**Spec:** `docs/superpowers/specs/2026-12-20-today-cards-design.md`

## Global Constraints

- Flutter binary: `.fvm/flutter_sdk/bin/flutter` (the PATH one is too old).
- Imports: `package:loomia/...`; Material from `package:material_ui/material_ui.dart`, never `flutter/material.dart`.
- Theme tokens only (`AppSpacing`, `AppRadii`, `LoomiaColors`, `AvatarSize`); no hard-coded colour, radius, font size or spacing in widgets. `FilledButton.tonal` takes `style: AppTheme.tonal(context)`.
- `lib/core/ui` never imports `lib/features/...`.
- Card padding: vertical `AppSpacing.lg`, horizontal `AppSpacing.md`. ⋯ and ring: 44 px slots each, `AppSpacing.sm` between, top-aligned with the text. Helpers: `AppSpacing.ms` above, natural width.
- A card with no menu entries shows no ⋯. A card with a menu and no ring keeps the ring's slot empty.
- Badge: 18 px circle for the 40 px row avatar (derive from `AvatarSize`, e.g. `diameter * 0.45`), 12 px icon, muted icon on surface, separated by a card-colour ring, bottom right. Neutral, same style for every stage.
- Icons: Prospect sprout (`Icons.eco_outlined` or closest), Customer `Icons.shopping_bag_outlined`, Team `Icons.group_outlined`.
- Badge tooltip = stage label ("Customer"); avatar semantics read "Marie Dupont, Customer".
- ⋯ tooltip: existing key `contactMore` ("More"). Menu Later: existing `nextStepLater`. Catch up's menu entry: existing `todayCatchUpNotNow`. No new ARB keys expected; any new one goes in `lib/l10n/app_en.arb` only, with a description.
- No change to what any action writes, its undo, snackbar or history text.
- Never commit goldens made locally; regenerate through CI (README → *Golden tests*).
- Quality before claiming done: `dart format .`, `flutter analyze` = "No issues found!", `flutter test`.

## Review Focus

1. A long French reason with ⋯ and the ring: the text wraps beside them, never under or over them; the name never clips (pinned in Task 2 with a 320 px wide test).
2. Busy card: the ring, the helpers and every menu entry are disabled during a write; a second tap does nothing (Task 3).
3. Catch up ring then the sheet is cancelled: the ring never fills, the row stays (Task 3).
4. A badge on a photo avatar: still drawn on top, and a tap on the badge still opens the card (the tooltip must not swallow taps) (Task 1).
5. Screen reader: one node reads "name, stage", not the name twice; the ring's label is the card's done label; the ⋯ reads "More" (Tasks 1, 2).

---

### Task 1: Avatar badge and stage icons; Contacts list and filter chips

**Files:**
- Modify: `lib/core/ui/loomia_avatar.dart`, `lib/core/ui/contact_row.dart`
- Modify: `lib/features/contacts/presentation/people_copy.dart`, `stage_filter.dart`, `contact_list.dart`
- Test: `test/core/ui/loomia_avatar_test.dart`, `test/core/ui/contact_row_test.dart`, `test/features/contacts/presentation/contact_list_test.dart`

**Interfaces:**
- Produces: `typedef AvatarBadge = ({IconData icon, String label});` in `loomia_avatar.dart`; `LoomiaAvatar({..., AvatarBadge? badge})`, `PhotoAvatar({..., AvatarBadge? badge})`, `ContactRow({..., AvatarBadge? badge})`.
- Produces: `IconData stageIcon(Stage stage)` and `AvatarBadge stageBadge(AppLocalizations l10n, Stage stage)` in `people_copy.dart`, next to `stageLabel`.

- [ ] **Step 1: Failing tests**
  - `loomia_avatar_test`: `badge shows its icon at the bottom right`: pump `LoomiaAvatar(name: 'Marie Dupont', badge: (icon: Icons.shopping_bag_outlined, label: 'Customer'))`; expect `find.byIcon(Icons.shopping_bag_outlined)` one; the icon's centre is right of and below the avatar's centre.
  - `badge semantics read name and stage`: `find.bySemanticsLabel('Marie Dupont, Customer')` finds one, `find.bySemanticsLabel('Marie Dupont')` finds none.
  - `no badge, no icon`: plain avatar has no `Icon`.
  - `badge long press shows the label`: longPress the badge icon, pump, `find.text('Customer')` one (Tooltip).
  - `contact_row_test`: `tap on the badge opens the row`: ContactRow with a badge and `onTap`; tap the badge icon; onTap called once.
  - `contact_list_test`: a customer row has no `LoomiaChip` descendant and has `Icons.shopping_bag_outlined`; the filter chips show `stageIcon` for each stage.
- [ ] **Step 2: Run, expect fail** (`.fvm/flutter_sdk/bin/flutter test test/core/ui/loomia_avatar_test.dart test/core/ui/contact_row_test.dart test/features/contacts/presentation/contact_list_test.dart`).
- [ ] **Step 3: Implement.** `LoomiaAvatar` stacks the badge (Positioned bottom-right, a little outside the circle with no clip, the way `avatar_control.dart` places its camera badge). The badge's Semantics merge into the avatar's label (`'$name, ${badge.label}'`). The `Tooltip` wraps only the badge circle and must not absorb a tap (`Tooltip` with `triggerMode: TooltipTriggerMode.longPress` on touch). `ContactRow` passes `badge` to its avatar. In `contact_list.dart`, drop the `trailing: LoomiaChip(stageLabel…)` and pass `badge: stageBadge(l10n, person.stage)`. In `StageFilter`, add `avatar: Icon(stageIcon(stage))` to each stage `FilterChip` (it also serves the people picker).
- [ ] **Step 4: Run, expect pass.** Also run `flutter analyze`.
- [ ] **Step 5: Commit** `feat(contacts): stage as an icon badge on the avatar (#671)`.

### Task 2: `ActionItem` menu, helpers, top-right [⋯][ring], padding

**Files:**
- Modify: `lib/core/ui/action_item.dart`, `lib/core/ui/tick_ring.dart`
- Test: Create `test/core/ui/action_item_test.dart`; `test/core/ui/tick_ring_test.dart`

**Interfaces:**
- Consumes: `AvatarBadge` (Task 1).
- Produces on `ActionItem`:
  - `List<ActionMenuEntry>? menu`, with `typedef ActionMenuEntry = ({String label, VoidCallback? onTap});` (a null `onTap` means disabled);
  - `List<Widget>? helpers`;
  - `AvatarBadge? badge` (passed to `PhotoAvatar`);
  - `bool tick = true` (false means the ring calls `onResolve` without drawing: Catch up).
  - The existing `actions` and `footer` stay for now; Task 4 removes them.
- Produces on `TickRing`: `bool draws = true`; false makes a press call `onPressed` without `_draw()`.

- [ ] **Step 1: Failing tests** in `action_item_test.dart`:
  - `ring and menu sit top right, menu left of ring`: an item with `onResolve`, `menu: [(label: 'Later', onTap: …)]`. The `PopupMenuButton` is left of the `TickRing`, both tops within `AppSpacing.sm` of the title's top, each at least 44 px wide.
  - `menu entry fires its callback`: tap the tooltip 'More', tap 'Later', the callback runs once.
  - `disabled entry does nothing`: `onTap: null`, tap 'Later', no call, the menu still closes.
  - `no menu, no ⋯`: `find.byTooltip('More')` finds none.
  - `menu without ring keeps the ring's slot`: two items in a Column, one with a ring and a menu, one with only a menu. Their ⋯ buttons share the same x.
  - `helpers under the text, natural width`: `helpers: [FilledButton.tonal(child: Text('Message'))]`. The button's top is below the reason's bottom by `AppSpacing.ms`, and its width is less than half the card's.
  - `padding`: the title's top is `AppSpacing.lg` below the card's top, and the avatar's left is `AppSpacing.md` from the card's left.
  - `long French reason wraps beside the controls`: a 320 px wide surface, a 120-character reason. No overflow exception, and the reason's right edge is left of the ⋯'s left edge.
  - `badge reaches the avatar`: with `badge`, `find.bySemanticsLabel('Marie Dupont, Customer')`.
  - `tick: false never fills`: tap the ring. `onResolve` is called, and the `TickRing`'s controller value stays 0 after `pumpAndSettle` (assert through `tick_ring_test` using `draws: false`).
- [ ] **Step 2: Run, expect fail.**
- [ ] **Step 3: Implement.** The trailing controls go into a top-aligned `Row` after the text column: `if (menu?.isNotEmpty) PopupMenuButton<VoidCallback?>` with tooltip `l10n.contactMore`, a `more_horiz` icon, `enabled` items per entry (pattern in `contact_details.dart:246`), then the ring, or a 44 px `SizedBox` when there is a menu but no `onResolve`. The ring appears when `onResolve != null && actions == null && footer == null` (legacy) or when `helpers`/`menu` are used. The avatar and the controls are top-aligned (mockup 69559), no longer centred on the card, so `IntrinsicHeight` can go. `helpers` render as a `Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs)` under the text column, inside it, so they line up with the text. Padding is `EdgeInsets.symmetric(vertical: AppSpacing.lg, horizontal: AppSpacing.md)`.
- [ ] **Step 4: Run** the new tests plus `test/core/ui`; expect pass. `flutter analyze`.
- [ ] **Step 5: Commit** `feat(ui): ActionItem menu, helpers and top-right ring (#671)`.

### Task 3: Today and Calendar cards on the new shape

**Files:**
- Modify: `lib/features/today/presentation/today_page.dart` (`_whatsNext`, `_date`, `_laterButton`, `_followUp`, `_row`, `_plan`)
- Modify: `lib/features/team/presentation/check_in_items.dart`, `lib/features/calendar/presentation/people_block.dart`
- Test: `test/features/today/*_test.dart` (the Today list tests, e.g. `today_tasks_test.dart` and the one covering people rows), `test/features/team/presentation/check_in_items_test.dart`, `test/features/calendar/presentation/calendar_people_test.dart`

**Interfaces:**
- Consumes: `ActionItem.menu/helpers/badge/tick` (Task 2), `stageBadge` (Task 1).

The table (spec, "Every Today people card"). Every card gets `badge: stageBadge(l10n, person.stage)` and loses `tag: LoomiaChip(stageLabel…)`. Every Later entry is `(label: l10n.nextStepLater, onTap: busy || later == null ? null : () => later(due))`.

| Card | onResolve (ring) | helpers | menu |
| --- | --- | --- | --- |
| DueStep plain | `onTick` | — | Later |
| DueStep with a template | `onTick` | `messageButton` | Later |
| DueStep isEvent | `onTick` | tonal Plan (`onPlan`), then `messageButton` if it has a template | Later |
| DueLoyalty | `onTick` | — | Later |
| DueDate | `onTick`, `resolveLabel: l10n.actionMarkAsDone` | `messageButton` | Later |
| DueFollowUp | `onFollowedUp`, `resolveLabel: l10n.eventFollowedUp` | tonal Going (`onGoing`) | Later, Remove (`todayRemoveInvite`, `onRemoveInvite`) |
| DueNext | none | — | Later |
| DueTask | `onTick` | — | none |
| Catch up (`check_in_items`) | `onCheckIn`, `tick: false`, `resolveLabel: l10n.contactLogSomething` | — | Not now (`onNotNow([person])`) |

- `messageButton` must render tonal (`AppTheme.tonal`) as a helper. Check its current style and keep it if it already is.
- The event-step Plan button is a local tonal `FilledButton` with `l10n.nextStepPlan`; Today no longer calls `planButtons`.
- The Calendar's `people_block.dart` row gets `badge` instead of `tag`.
- The catch-up swipe and the folded summary's Not now stay unchanged.

- [ ] **Step 1: Failing tests**, one per row of the table: the ring's tooltip; the helper texts; after tapping 'More', the menu texts; that tapping each fires the same controller callback the old button fired (the existing test fakes record calls, so reuse them). Plus:
  - `no stage chip on Today rows`: `find.text('Prospect')` none, the sprout icon present;
  - `busy card disables everything`: with the key in `busy`, the ring's `onPressed` is null, the helpers are disabled, and the menu entries are disabled;
  - `catch up ring opens the sheet and never fills`: tap the ring, `onCheckIn` is called once, after `pumpAndSettle` the row is still there;
  - the Calendar people row has the badge and no stage chip.
- [ ] **Step 2: Run, expect fail.**
- [ ] **Step 3: Implement** per the table. Delete `_laterButton` and `_plan` if they end up unused.
- [ ] **Step 4: Run** `flutter test test/features/today test/features/team test/features/calendar`, then the whole suite except goldens; expect pass. `flutter analyze`.
- [ ] **Step 5: Commit** `feat(today): one card shape for every person (#671)`.

### Task 4: Contact page step card; remove the old ActionItem params

**Files:**
- Modify: `lib/features/contacts/presentation/next_step_section.dart` (`_step`, `_actions`, `planButtons`, `_later` doc comment)
- Modify: `lib/core/ui/action_item.dart` (remove `actions` and `footer` if no caller is left), `lib/core/ui/ui_preview.dart`, plus any other remaining caller found by `rg -n "ActionItem\(" lib`
- Test: `test/features/contacts/presentation/next_step_card_test.dart`

**Interfaces:**
- Consumes: Task 2's `ActionItem` API.

- `_step`: `onResolve: () => onTick(on)` always. The helpers are tonal Plan (event step, `onPlan`) and `messageButton` when there's a template, in that order. The menu is `[(label: l10n.nextStepLater, onTap: busy || onLater == null ? null : () => onLater!(on))]` for **every** step, event or not. `_later` already calls `postponeStep` for any `OnStep`; fix its doc comment, which still says "on an event step".
- No badge here: these cards use `icon:`, not an avatar.
- `planButtons` is deleted if neither Today nor the contact page uses it any more.
- `loyalty_sheet.dart:145`'s `footer:` belongs to another widget, so check it before you remove `ActionItem.footer`.

- [ ] **Step 1: Failing tests**:
  - `plain step: ring, Later in menu`: no 'Mark as done' text button, the ring's tooltip is `nextStepMarkDone(label)`, 'More' then 'Later' calls `onLater` with the step;
  - `event step: ring, Plan helper, Later in menu`;
  - `step with template: Message helper and ring`;
  - `busy: helpers and menu disabled`.
- [ ] **Step 2: Run, expect fail.**
- [ ] **Step 3: Implement.** Then remove `ActionItem.actions`/`footer` and the legacy ring condition if `rg` shows no caller.
- [ ] **Step 4: Run** the full `flutter test` (goldens will differ on non-Linux; ignore golden mismatches locally), `dart format .`, `flutter analyze`.
- [ ] **Step 5: French check:** `flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`, then open `build/review/goldens_fr/` PNGs for Today, Contacts and the contact page. Look for overflow, clipped buttons and mid-word breaks; fix the layout, not the copy.
- [ ] **Step 6: Commit** `feat(contacts): next step card on the Today shape (#671)`.

Goldens are regenerated by the controller through CI after Task 4 (`gh workflow run CI --ref <branch> -f update-goldens=true`), not by an implementer.
