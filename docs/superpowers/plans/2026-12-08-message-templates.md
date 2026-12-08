# Message templates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Per-user message templates with placeholders, optionally on workflow steps. A Message sheet previews and edits the filled-in text, then sends it via WhatsApp, SMS, the share sheet, or the clipboard.

**Architecture:** New feature `lib/features/messages/{domain,data,presentation}`. It has one table, `message_template`, a nullable `workflow_step.message_template_id`, and an idempotent `seed_message_templates(p_lang)` RPC that the app calls after `seed_workflows`. Filling placeholders and normalising phone numbers are pure Dart in `domain/`. The sheet is opened from the step cards (Today and Next step) and from the contact page's existing Message action.

**Tech Stack:** Flutter (`fvm flutter`), flutter_riverpod, Supabase (Postgres, pgTAP), url_launcher (already there), share_plus (new).

**Spec:** `docs/superpowers/specs/2026-12-08-message-templates-design.md`. Mockup: FigCraft, Loomia file, "04 — Screens (Light)" → "Message templates — #628".

## Global Constraints

- Issue #628, branch `feature/628-message-templates`, Conventional Commits. The PR says `Closes #628` and fills the **Database** section: additive, safe for the released app, no Edge Function to deploy.
- Migration via `supabase migration new message_templates`: RLS on, owner policies, `revoke all ... from anon, authenticated`, then explicit grants, all in the same file. `schema_rls_test.sql` must pass.
- `share_plus` is the only new dependency, with a pubspec comment: "The share sheet for Message → Other app… (#628): nothing in the SDK or url_launcher opens it." Check its current API with Context7 before use.
- Plain text only. Placeholders are stored as `{first_name}`, `{full_name}`, `{my_first_name}`.
- Sending never ticks the step and never writes history.
- English copy in `app_en.arb` with descriptions. The French hints in descriptions are « Modèles de message », « Modifier le modèle », « Nouveau modèle », « Modèle de message (facultatif) », informal *tu*.
- Theme tokens only, `package:loomia/...` imports, `material_ui`. Goldens only through CI. French render check: `fvm flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr`.
- Done means `dart format .`, `fvm flutter analyze` reports "No issues found!", `fvm flutter test` passes, `supabase test db` passes, then `graphify update .`.

## Review Focus

1. A contact whose name is a single word: `{full_name}` equals `{first_name}`, with no trailing space (Task 2 test `single-word name`).
2. A user with an empty first name: `{my_first_name}` disappears with no double space or leftover blank line, and "Hi ," does not appear either (Task 2 test `empty value collapses spaces`).
3. A phone stored as `+33 6 12 34 56 78`, `0033…`, `06.12.34.56.78` or `(514) 555-1234` with region CA: the first three give `33612345678`, the last gives null (Task 3 tests).
4. A template deleted while a step uses it: the step keeps working and the Message button disappears (Task 1 pgTAP `delete sets null`, Task 7 widget test `no template, no button`).
5. Opening a template after typing in the sheet asks before replacing the text, and Cancel keeps the typed text (Task 6 test `replace asks`).

---

### Task 1: Database

**Files:**
- Create: `supabase/migrations/<ts>_message_templates.sql`
- Create: `supabase/tests/message_templates_test.sql`

**Interfaces:**
- Produces: table `public.message_template(id, owner_id, name, body, created_at, updated_at)` with `unique (id, owner_id)`. Column `public.workflow_step.message_template_id uuid null` with `foreign key (message_template_id, owner_id) references public.message_template (id, owner_id) on delete set null (message_template_id)`. RPC `public.seed_message_templates(p_lang text) returns void`, granted to `authenticated`.

- [ ] **Step 1: Write the pgTAP test** (`plan(N)`, two users like `tags_test.sql`):
  - `a template saves`; `a blank name is refused` and `a blank body is refused` (23514)
  - `b cannot see a's templates` (count 0 as b)
  - `a step cannot point to b's template` (23503)
  - `delete sets null`: deleting a's template leaves the step with `message_template_id is null` and the step still there
  - Seed: after `seed_workflows('en', current_date)`, then `seed_message_templates('en')`, the user has 9 templates (Samples 4, Wellness check invite 1, Workshop invite 1, unboxing and consultation shared by New customer and Onboarding 2, mentoring 1). The step labelled 'First contact (offer)' has a template. 'Give access to the training' has none.
  - `seeding twice adds nothing`
  - `seeding keeps a step's own template`: a step whose template was set before seeding keeps it
  - `a renamed step is not linked`: rename 'Ask for feedback' before seeding, it gets null
  - `french labels link`: after `seed_workflows('fr', …)` and `seed_message_templates('fr')`, 'Premier contact (proposition)' has a template
- [ ] **Step 2:** Run `supabase test db`. Expect FAIL (relation does not exist).
- [ ] **Step 3: Write the migration.** Model the table, trigger, policies, revoke and grants on the `tag` table (`20261015155019_contact_tags.sql`): grant select, insert and delete, plus update (name, body). Add the marker table `message_template_seeded(owner_id uuid primary key default auth.uid() references auth.users on delete cascade)` with select and insert own. The seed function is `security invoker`, `set search_path = ''`, and takes `pg_advisory_xact_lock` with the marker check like `seed_workflows`. It inserts the starter templates in `p_lang`, then links them with `update public.workflow_step set message_template_id = … where message_template_id is null and label = any(array[<en label>, <fr label>])`. The starter set and step labels are in the spec → Seeding (the EN and FR labels are in `20261109212601_mentorat_defaults.sql`). Template bodies are short, warm and informal (FR *tu*), each using `{first_name}`, and signed with `{my_first_name}` where natural. Keep them out of any sales or MLM tone. The PR asks the tester to review the French.
- [ ] **Step 4:** Run `supabase test db`. Expect all pass, `schema_rls_test` included.
- [ ] **Step 5:** Commit `feat(db): message templates table and seed (#628)`.

### Task 2: Placeholders (domain)

**Files:**
- Create: `lib/features/messages/domain/message_template.dart`, `lib/features/messages/domain/placeholders.dart`
- Test: `test/features/messages/domain/placeholders_test.dart`

**Interfaces:**
- Produces:
  - `class MessageTemplate { const MessageTemplate({required String id, required String name, required String body}); }`, where `body` is in the stored form
  - `enum Placeholder { firstName('first_name'), fullName('full_name'), myFirstName('my_first_name'); final String key; String get token => '{$key}'; }`
  - `String fillTemplate(String body, {required String firstName, required String fullName, required String myFirstName})`
  - `String toShown(String stored, Map<Placeholder, String> labels)` and `String toStored(String shown, Map<Placeholder, String> labels)`, where labels are the localised words without braces, e.g. `prénom`

- [ ] **Step 1: Tests:**
  - `fills all three`: `fillTemplate('Hi {first_name}, {my_first_name}', firstName: 'Anaïs', fullName: 'Anaïs Durand', myFirstName: 'Pauline') == 'Hi Anaïs, Pauline'`
  - `single-word name`: fullName 'Anaïs' gives 'Anaïs'
  - `empty value collapses spaces`: `fillTemplate('Hi {first_name} !\n\n{my_first_name}', firstName: 'Jo', fullName: 'Jo', myFirstName: '') == 'Hi Jo !'` (trailing blank lines trimmed, internal double spaces collapsed to one)
  - `unknown braces stay`: `'{price}'` is unchanged
  - `round trip`: `toStored(toShown(s, fr), fr) == s` with `fr = {firstName: 'prénom', fullName: 'nom complet', myFirstName: 'mon prénom'}`
  - `longest label first`: `toStored('{mon prénom}', fr) == '{my_first_name}'`, not a partial `prénom` match
- [ ] **Step 2:** Run `fvm flutter test test/features/messages/domain/placeholders_test.dart`. Expect FAIL.
- [ ] **Step 3:** Implement with plain `replaceAll` on whole `{…}` tokens. Map labels so a token matches only with its braces.
- [ ] **Step 4:** Run it. Expect PASS.
- [ ] **Step 5:** Commit `feat(messages): template placeholders (#628)`.

### Task 3: Send links (domain)

**Files:**
- Create: `lib/features/messages/domain/send_links.dart`
- Test: `test/features/messages/domain/send_links_test.dart`

**Interfaces:**
- Produces:
  - `String? whatsappNumber(String phone, String? region)`: digits only, international, or null
  - `Uri whatsappUri(String number, String text)` gives `https://wa.me/<number>?text=<encoded>`
  - `Uri smsUri(String phone, String text, {required bool ios})` gives `sms:<digits and +>?body=` on Android and `sms:<…>&body=` on iOS. Use `_dialable`'s rule from `contact_details.dart` (move it here and import it back).

- [ ] **Step 1: Tests:** `'+33 6 12 34 56 78'` with any region gives `'33612345678'`. `'0033612345678'` gives `'33612345678'`. `'06.12.34.56.78'` with `'FR'` gives `'33612345678'`, with `'BE'` gives `'32612345678'`, with null gives null, with `'US'` gives null. `'(514) 555-1234'` with `'CA'` gives null. `whatsappUri('33612345678', 'Salut Anaïs ! 😊').toString()` encodes the text (`Uri.encodeQueryComponent` of it). The two `smsUri` forms.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement. The map is `{'FR': '33', 'BE': '32', 'CH': '41', 'LU': '352', 'GB': '44'}`, with the comment `// ponytail: trunk-0 regions only; add one when a user's numbers need it`.
- [ ] **Step 4:** Run. Expect PASS.
- [ ] **Step 5:** Commit `feat(messages): WhatsApp and SMS links (#628)`.

### Task 4: Repository, controller, step link

**Files:**
- Create: `lib/features/messages/data/message_template_repository.dart`, `lib/features/messages/presentation/message_templates_controller.dart`
- Modify: `lib/features/workflows/domain/workflow.dart` (`WorkflowStep.messageTemplateId`), `lib/features/workflows/data/workflow_repository.dart` (`workflowFromRow`, `addStep` and `updateStep` get `String? messageTemplateId`)
- Test: `test/features/messages/fake_message_template_repository.dart`, `test/features/messages/presentation/message_templates_controller_test.dart`, and extend `test/features/workflows/data/workflow_repository_test.dart` and `fake_workflow_repository.dart`

**Interfaces:**
- Consumes: `MessageTemplate` (Task 2)
- Produces:
  - `class MessageTemplateRepository { Future<List<MessageTemplate>> list(); Future<MessageTemplate> add(String name, String body); Future<void> update(MessageTemplate t); Future<void> delete(String id); Future<void> seed(String lang); }`, which throws only `PeopleFailure` through `guardPeople`, modelled on `TagRepository`
  - `messageTemplateRepositoryProvider`
  - `messageTemplatesProvider`, an `AsyncNotifierProvider.family<MessageTemplatesController, List<MessageTemplate>, String?>` sorted by `searchKey(name)` with no retry. `build()` first awaits `ref.watch(workflowsProvider(owner).future)` (so its seed has run), then `seed(seedLanguage(...))`, then `list()`.
  - `Future<T> editMessageTemplates<T>(WidgetRef ref, Future<T> Function(MessageTemplateRepository) write)`. Its `edit` also invalidates `workflowsProvider(owner)`, because a delete nulls step links.
  - `List<MessageTemplate> watchMessageTemplates(WidgetRef ref)`
  - `MessageTemplate? findTemplate(List<MessageTemplate> all, String? id)`

- [ ] **Step 1: Tests:** `seeds after workflows` (the fake records call order: `seed_workflows` before `seed`). `signed out is empty`. `sorted by name, accents ignored`. `delete reloads workflows`. `workflowFromRow reads message_template_id`. `updateStep sends message_template_id`.
- [ ] **Step 2:** Run the files. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run them. Expect PASS.
- [ ] **Step 5:** Commit `feat(messages): templates repository and controller (#628)`.

### Task 5: Settings → Message templates, and the step's template field

**Files:**
- Create: `lib/features/messages/presentation/message_templates_settings.dart` (list plus `showTemplateSheet`), `lib/features/messages/presentation/messages_preview.dart`
- Modify: `lib/app/router/routes.dart` (`settingsMessageTemplatesSegment = 'message-templates'`, path and name), `lib/app/router/` (GoRoute), `lib/features/settings/presentation/settings_page.dart` (`SettingsSection.messageTemplates` after `tags`, row, pane), `lib/features/workflows/presentation/step_sheet.dart` (`StepDraft.messageTemplateId`, a "Message template" dropdown with None first, then templates by name), `lib/l10n/app_en.arb`
- Test: `test/features/messages/presentation/message_templates_settings_test.dart`, `test/features/workflows/presentation/step_sheet_test.dart`, `test/features/settings/presentation/settings_page_test.dart`

**Interfaces:**
- Consumes: Task 4 providers, `toShown` and `toStored` (Task 2)
- Produces: `Routes.settingsMessageTemplates`; `StepDraft` with `String? messageTemplateId`

- [ ] **Step 1: Widget tests:**
  - `lists templates with the steps using them`: the subtitle reads "Onboarding · step 3", from workflows whose steps carry the id
  - `new template saves stored tokens`: tap the Prénom chip, type, save, and the fake receives `{first_name}`
  - `chip inserts at the cursor`
  - `blank name or text is refused`
  - `delete asks, names the step count`
  - `step sheet saves the picked template`, and `None saves null`
  - `settings shows the Message templates row`
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement. Pattern the list and editor on `tags_settings.dart` and `LoomiaDialog`. The editor hint line reads "WhatsApp: \*bold\*, \_italic\_, \~strike\~". Add `@Preview`s (list, editor, step sheet with template) to `messages_preview.dart` and `workflows_preview.dart`.
- [ ] **Step 4:** Run. Expect PASS. Run the French render and open `build/review/goldens_fr/` for these screens (look for overflow and truncation).
- [ ] **Step 5:** Commit `feat(messages): message templates in Settings and on steps (#628)`.

### Task 6: The Message sheet

**Files:**
- Create: `lib/features/messages/presentation/message_sheet.dart`
- Modify: `pubspec.yaml` (`share_plus` with the comment from Global Constraints), `lib/l10n/app_en.arb`, `messages_preview.dart`
- Test: `test/features/messages/presentation/message_sheet_test.dart`

**Interfaces:**
- Consumes: Tasks 2–4, `firstName(Person)` from `people_copy.dart`, `accountProvider` (`firstName`), `openExternal`
- Produces: `Future<void> showMessageSheet(BuildContext context, Person person, {String? templateId})`, plus `MessageForm` (pure, for tests and previews) with injectable `onLaunch(Uri)`, `onShare(String)`, `onCopy(String)`, `bool web`, `bool ios`, `String? region`

- [ ] **Step 1: Widget tests:**
  - `opens filled`: templateId given, the text field shows the filled body
  - `opens blank, focused`: no template, empty field, "None" picked
  - `replace asks`: typed text, then pick a template, a dialog appears. Cancel keeps the typed text; Replace fills.
  - `WhatsApp main with a phone`: tap, and `onLaunch` gets `wa.me` with the edited text
  - `SMS with a phone`
  - `no phone: Copy main, no WhatsApp or SMS`
  - `instagram: Copy then opens profile`
  - `web: Copy only`
  - `region unknown: Other app main, no WhatsApp`
  - `nothing ticked`: the fake people repository records no tick and no activity after any send
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement. Region comes from `PlatformDispatcher.instance.locale.countryCode` in `showMessageSheet`, never in the form. Copy goes through `Clipboard.setData` and a snackbar. The sheet closes after a send. Edits are never saved back.
- [ ] **Step 4:** Run. Expect PASS. Do the French render check for the sheet (four buttons on 390 px).
- [ ] **Step 5:** Commit `feat(messages): message sheet (#628)`.

### Task 7: Entry points

**Files:**
- Modify: `lib/features/today/presentation/today_page.dart` (`TodayView.onMessage: void Function(DueStep)?`). The item's `actions` gets a tonal **Message** button when `step.step.messageTemplateId` resolves to a template: `[Message, Mark as done]` on a plain step and `[Plan, Message, Later]` on an event step. `lib/features/contacts/presentation/next_step_section.dart` (`NextStepCard.onMessage: ValueChanged<OnStep>?`, same rule). `lib/features/contacts/presentation/contact_details.dart`: the Message hero button calls a new `VoidCallback onMessage`, shows for every contact, and `messageUri` is deleted. Call keeps `callUri`. `contact_page.dart` wires `showMessageSheet`. Update the preview files.
- Test: `test/features/today/presentation/today_page_test.dart`, `test/features/contacts/presentation/next_step_section_test.dart`, `test/features/contacts/presentation/contact_details_test.dart`

**Interfaces:**
- Consumes: `showMessageSheet` (Task 6), `findTemplate` and `watchMessageTemplates` (Task 4)

- [ ] **Step 1: Tests:** `step with template shows Message`, `no template, no button` (including a deleted template id), `event step: Plan, Message, Later`, `Message opens the sheet with the step's template`, `contact Message opens a blank sheet`, `email-only contact shows Message`.
- [ ] **Step 2:** Run. Expect FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run. Expect PASS. Do the French render check for Today and the contact page (three buttons on an event step).
- [ ] **Step 5:** Commit `feat(messages): Message on step cards and the contact page (#628)`.

### Task 8: Finish

- [ ] Run `dart format .`, `fvm flutter analyze` (No issues found!), `fvm flutter test` and `supabase test db`, all green.
- [ ] Run `graphify update .`.
- [ ] Open the PR (template: Ticket `Closes #628`; Database: additive, safe for the released app, no Edge Function). Ask the tester to review the French starter templates. Regenerate goldens through CI as in README → *Golden tests*.
