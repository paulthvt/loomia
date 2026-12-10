# Message templates — design

Date: 2026-12-08 · Issue: #628 (`feature/628-message-templates`) · Mockup: Figma "04 — Screens (Light)" → section "Message templates — #628".

## Intent

A Loomia user writes the same messages to contacts again and again: offering samples, checking they arrived, asking for feedback, booking a call. Templates let them send those in a tap, filled in for the person, always checked and editable before sending. The main tester sends almost everything through WhatsApp.

Success: from a step's card on Today, two taps put a personalised message in the right WhatsApp chat.

## Goals

- Per-user message templates: a name and a plain-text body with placeholders.
- An optional template on each workflow step; the step's card gets a **Message** button when it has one.
- A Message sheet: pick a template (or none), see the filled-in text, edit it, send.
- Send via WhatsApp (straight to the contact's chat), any other app (share sheet), or copy.
- Same sheet outside workflows, from the contact page's existing **Message** action.
- Starter templates in the user's language, linked to the default workflows' steps.
- Templates managed in Settings → Message templates (FR « Modèles de message »).

## Non-goals

- Rich text. Every send path takes plain text; WhatsApp's own `*bold*` / `_italic_` / `~strike~` markers already work as typed characters. A hint line in the editor mentions them.
- Templates on event-type steps (`event_workflow_step`, e.g. "Reminder (the day before)"). They target a whole group of attendees; a separate feature.
- Sending from inside Loomia, delivery tracking, sending to several people at once.
- A "preferred app" setting. WhatsApp is the main button for everyone.
- Placeholders beyond the fixed list below.

## Anti-goals

- Sending never ticks the step, and never writes to the contact's history: Loomia can't know the message was actually sent or answered. The sheet says so ("Nothing is ticked: the step stays to do").
- No template is sent without the user seeing the final text.
- Nothing in copy reads as a sales script or MLM tool (AGENTS.md).

## Constraints

- Supabase: new table with RLS, owner policies, `revoke all` then explicit grants, in one migration; `schema_rls_test.sql` must pass. The change is additive (new table, nullable column, new function), so it's safe for the released app.
- Dependencies: `share_plus` is the only new one (share sheet). Its pubspec comment gives the reason. Clipboard comes from the Flutter SDK; WhatsApp and the other apps open through the existing `url_launcher` (`core/ui/open_external.dart`).
- Copy: English in `app_en.arb` with descriptions. The French wording asked for is « Modèles de message », « Modifier le modèle », « Nouveau modèle », « Modèle de message (facultatif) »; put it in the descriptions for Weblate. Informal register (*tu*).
- Starter template bodies live in SQL in both languages, like `seed_workflows` (not Weblate). The French must be reviewed by the user's tester before merge.
- Mobile, tablet and desktop layouts per `context.screenSize`; the sheet is a `LoomiaDialog`-style sheet like the step sheet.

## Approaches considered

1. **Templates table, steps point to it — picked.** `message_template` per user; `workflow_step.message_template_id` nullable, `on delete set null`. One edit updates every step using it; one template can serve several workflows. Works with the existing RLS and sync.
2. Text stored on each step, plus a separate library for messages sent outside workflows. Simple to edit in place, but the same message lives in two places and drifts.
3. Templates on the device only. No migration, but they wouldn't follow the user across devices and a reinstall loses them. Ruled out.

Send mechanism, also decided: **WhatsApp direct + share sheet + copy** (over share sheet only: the share sheet doesn't know the recipient, so she'd search the contact every time; over WhatsApp only: dead end without a phone or for Instagram contacts).

## Design

### Data

```
message_template
  id           uuid pk default gen_random_uuid()
  owner_id     uuid not null default auth.uid() references auth.users on delete cascade
  name         text not null check (length(trim(name)) > 0)
  body         text not null check (length(trim(body)) > 0)
  created_at   timestamptz not null default now()

workflow_step.message_template_id uuid null references message_template on delete set null
```

RLS: owner select/insert/update/delete. A step may only point to its owner's template: enforce with a check in the existing step update path or a trigger (builder's call), tested in a pgTAP test next to the others.

### Placeholders

Fixed list, stored language-neutral in the body: `{first_name}`, `{full_name}`, `{my_first_name}` (the user's own first name from the account). In the editor they show localised (`{prénom}`, `{nom complet}`, `{mon prénom}` in French) and are converted on load/save; tappable chips insert them at the cursor. Filling: plain string replace, pure Dart in `domain/` with a unit test. A missing value becomes empty, with the double space collapsed. Unknown `{…}` text is left as typed.

### Seeding

New RPC `seed_message_templates(p_lang text)`, idempotent through its own marker (like `workflow_seeded`), called by the app after `seed_workflows` on load. It inserts the starter templates in `p_lang`. It then links each one to the caller's workflow steps whose label still equals the default label (EN or FR), and only to steps with no template yet. This covers new accounts and the two existing ones with one path. `seed_workflows` keeps its signature.

Starter set, one template per message-shaped default step (copy written in the PR, reviewed by the tester):
- Samples: First contact (offer) · Check they arrived · Ask for feedback · Offer a wellness check or a workshop
- Wellness check invite: Offer and book the wellness check
- Workshop invite: Invite to a workshop
- New customer: Book the unboxing call · Offer a wellness consultation
- Onboarding: Book the unboxing call · Offer a wellness consultation · Plan the mentoring

"Give access to…" steps get none. Identical messages share one template.

### Screens (see mockup)

- **Step card** (Today → people to follow up, and the contact's Next step): a **Message** button when the step has a template. Opens the sheet with it picked.
- **Contact page**: the existing **Message** action (today: SMS or Instagram link) opens the sheet with no template picked and an empty, focused text field. The template menu at the top fills the text; if the user has already typed something, it asks before replacing it.
- **Message sheet**: title "Message to <first name>", template menu (None + all templates, by name), editable multi-line text, then:
  - **WhatsApp** (main), shown when the contact has a phone and the platform isn't web: `https://wa.me/<digits>?text=<encoded>`.
  - **SMS**: shown when the contact has a phone and the platform isn't web: `sms:<digits>` with the body (`?body=` on Android, `&body=` on iOS). Keeps the direct-to-thread SMS the contact page's Message action gives today.
  - **Other app…**: share sheet with the text (`share_plus`), not on web.
  - **Copy**: clipboard + snackbar. On web, and for contacts with no phone, Copy is the main button. With an Instagram handle, Copy then opens their Instagram profile.
  - Closing the sheet discards the edits (they're per send, never saved back to the template).
- **Settings → Message templates**: list (name, plus the steps using it, e.g. "Onboarding · step 3"), **+ New template**, tap to edit. Desktop: right pane like Tags.
- **Template editor**: Name, Text, placeholder chips, WhatsApp formatting hint, Delete (asks first; "used by N steps, they'll lose their template"), Save.
- **Step sheet in the workflow editor**: one more optional field "Message template", None by default, picking from the list.

### Phone numbers for WhatsApp

`wa.me` needs the international number, digits only. Stored numbers may be local ("06 12 34 56 78"). Rule: a number starting `+` or `00` is used as is (digits only). A number starting with a single `0` gets the calling code of the device's region instead of the `0`, from a small map of trunk-`0` regions (FR 33, BE 32, CH 41, LU 352, GB 44). Any other number (no known region, or a form matching none of the three, such as a North American local number) hides WhatsApp, and Other app… becomes the main button. Builder check call: the users are in France, and a wrong guess would open the wrong chat. Mark it `ponytail:` with its ceiling. Unit-tested.

## Decided by the user

- Templates attach to workflow steps and can be used outside workflows; always previewed and editable.
- Send = WhatsApp direct + share sheet + copy (option C), plus SMS direct when the contact has a phone (after the builder check).
- Sending never ticks the step.
- Storage: templates table referenced by steps (approach 1).
- Outside a workflow: start blank or pick a template, both.
- French naming « Modèle(s) de message ».
- No rich text.

## Calls made in this design (check them)

- No history entry on send.
- Fixed placeholder list: first name, full name, my first name. Event date/time dropped along with event steps.
- The contact page's existing Message action becomes the entry point, instead of a new "Send a message" button as in the mockup. It now shows for every contact, email-only ones included (Copy + Other app…).
- Seeding through a new idempotent RPC that also back-fills existing accounts by default label.
- Phone normalisation rule above.
- Edits in the sheet are never saved back to the template.

## Left to the builder

PR split, widget structure, provider layout, exact copy of the starter templates (pending the tester's review), the sheet's layout on desktop, how the step/template owner check is enforced, and the test list (unit: filling, placeholder conversion, phone normalisation; widget: sheet, settings, step field; pgTAP: RLS, seeding, on-delete set null).
