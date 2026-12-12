# Message sheet rework (#637)

Follow-up to #628, from testing on device. Mockups: FigCraft, page "04 — Screens (Light)", section "Message sheet rework — #637". Approved 2026-12-11.

## Changes

1. **Starter links visible on first launch.** `MessageTemplateRepository.seed` returns whether it seeded now. It reads `message_template_seeded` first and skips the RPC when the row is there. On a first seed, the controller reloads the workflows so the steps show their template without a restart.
2. **Delete beside the title.** `LoomiaDialog` gets an optional `titleAction`. The template, step, event-step and tag sheets put a trash `IconButton` there, with the old button label as its tooltip; the footer button goes. The confirmations stay as they were.
3. **Formatting hint.** "Tap one to insert it" is dropped. The WhatsApp formatting line moves into an ⓘ beside "Text" that shows a tooltip on tap.
4. **Message sheet.**
   - Opened with no template and templates exist: a list first, "Blank message" on top, then each template with its first filled line. No keyboard. Tapping one goes to writing. From writing, "Change" goes back (Back instead of Cancel).
   - Writing: "Template: <name> · Change" replaces the dropdown. The keyboard opens only on a tap, except after "Blank message".
   - One split send button: the main send (WhatsApp, else Other app…, else Copy) and an arrow menu with the rest. No arrow when nothing else is left (web: Copy only).

## Approaches

- Split button: Flutter's Material has no split button. Two `FilledButton`s side by side plus a `MenuAnchor`, with the styles in `AppTheme`, and no new dependency.
- Picker: a list in the sheet rather than the dropdown, which hides the keyboard and covers the sheet.

## Calls I made

- The trash icon is neutral; the confirm that follows is red.
- With no templates at all (none yet, or still loading), the sheet opens straight on writing.
