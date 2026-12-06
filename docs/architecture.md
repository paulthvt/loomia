# Architecture

Scope of this document: the decisions baked into the foundation, and why. Kept
short on purpose.

## Principles

1. **Feature-first.** Code is grouped by product area, not by technical kind.
   Deleting a feature is deleting one folder.
2. **Layers on demand.** `presentation / domain / data` exist inside a feature
   only when that feature needs them. No empty abstractions, no interface with a
   single implementation.
3. **One source of truth per concern.** Colour, typography, spacing, routes: one
   file each. If a value appears in a widget, it is a bug.
4. **The UI never talks to infrastructure.** Widgets read providers; providers
   own the logic; repositories own I/O. This is what will keep Supabase
   swappable and testable.

## Directory map

```
lib/
  main.dart                      # runApp + ProviderScope
  app/
    app.dart                     # MaterialApp.router, theme + router wiring
    router/
      routes.dart                # every path/name constant
      app_router.dart            # GoRouter inside a provider
    theme/
      app_colors.dart            # light/dark ColorScheme  (PLACEHOLDER)
      app_typography.dart        # text ramp               (PLACEHOLDER)
      app_spacing.dart           # spacing + radius scale
      app_theme.dart             # the only place ThemeData is built
  core/
    layout/breakpoints.dart      # ScreenSize + context.screenSize
    supabase/                    # client provider + committed project config
    constants/ extensions/ utils/
  features/
    auth/                        # welcome, sign in, register, reset, guard
    billing/                     # RevenueCat entitlements, feature → entitlement map
    dashboard/ contacts/ follow_ups/ team/ goals/
test/                            # mirrors lib/
```

## Decisions

### State management — Riverpod

Chosen over Bloc and `provider`: compile-time-safe dependency lookup, no
`BuildContext` required to read state (so domain logic is testable as plain
Dart), and trivial override of any provider in tests — which is what will make
Supabase mockable without writing an interface for every repository.

Code generation (`riverpod_generator`) is deliberately **not** set up. It buys
little at this size and adds a build step. Add it when the number of providers
makes hand-written ones noisy.

`riverpod_lint` / `custom_lint` were also left out: they need a second analysis
pipeline (`dart run custom_lint`) that `flutter analyze` does not run, and the
current versions pin older transitive packages. Add later if provider misuse
actually shows up.

### Routing — GoRouter

URL-based, which the web build needs to behave like a real web app (shareable
links, back button, browser history), and it gives mobile deep links from the
same route table.

The router lives in a `Provider` rather than a global, so that when
authentication arrives it can `ref.watch` session state and use `redirect` to
separate authenticated from unauthenticated areas. `app_router.dart` documents
those extension points inline.

Signed-in screens sit in a `ShellRoute` whose `AppShell` (`lib/app/shell/`)
picks its chrome from `context.screenSize`: a floating dark sidebar on desktop, the same
sidebar collapsed to an icon rail on tablet, a floating dark pill bar on mobile (hidden on
Settings and detail screens). Settings is not a destination — it opens from the account block at
the bottom of the sidebar, or from the avatar in the gradient hero on mobile. Its sections (`/settings/account`,
`/settings/language`, `/settings/appearance`) are nested routes: on desktop they fill a pane beside the
Settings list without a transition; on mobile and tablet each is its own pushed
screen.

`/contacts` nests a second `ShellRoute` so that on desktop the list stays built
beside a pane that follows the URL. There is no `StatefulShellRoute`: a tab does not
keep its own stack, and nothing so far needs it to.

### Theming

`ThemeData` is built in exactly one place from three token files. The current
colours and type ramp are **placeholders** derived from a seed colour; the visual
identity is a separate step. Replacing `app_colors.dart` and
`app_typography.dart` re-skins the whole app, because widgets are required to
read `Theme.of(context)` and the `AppSpacing`/`AppRadii` scales.

Component themes (cards, inputs, buttons…) belong in `app_theme.dart`, not in
widgets.

### Design packages — material_ui, cupertino_ui

Since Flutter 3.47, Material and Cupertino ship as the pub packages
`material_ui` and `cupertino_ui`. The framework's `flutter/material.dart` and
`flutter/cupertino.dart` are frozen. Import `package:material_ui/material_ui.dart`,
never `flutter/material.dart`: they define separate `MaterialApp`, `Theme` and
`MaterialLocalizations` classes. A widget from the old library would not see
this app's theme or strings, and go_router would not detect the app
(`test/app/router/page_test.dart`). For the same reason, register
`lib/l10n/localizations_delegates.dart`, not
`AppLocalizations.localizationsDelegates`.

Material is the design system on every platform. The exception is **system
pickers** (date, time): they follow the platform, because a Material calendar
feels foreign on an iPhone. Use Cupertino (`CupertinoDatePicker` in a modal
popup) on iOS. Use Material (`showDatePicker`) on Android and the web; on the
web, a mouse and keyboard suit the Material calendar better than a wheel. Branch
on `!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS`. `cupertino_ui`
becomes a direct dependency with the first picker.

### Responsiveness

Three layout classes — `mobile`, `tablet`, `desktop` — behind
`context.screenSize`. Screens branch on the enum, never on raw pixel widths, so
thresholds move in one file. `Breakpoints.maxContentWidth` caps line length on
very wide screens.

The visual identity stays identical across platforms; only layout and navigation
patterns adapt.

### Backend — Supabase

Supabase arrived with auth (#21): the client is a provider in
`core/supabase/`, its project URL and publishable key are committed there, and
all access sits behind `features/<x>/data/` repositories. The service-role key
is not in this repo and must never be.

The project itself is described by `supabase/` (#28), not by the dashboard:

- `supabase/config.toml` holds the auth settings (Site URL, redirect URLs,
  email confirmation, password length, Google). It was pulled from the hosted
  project; a change there is a PR here first. Secrets are `env(...)` references,
  never values.
- `supabase/migrations/` is the only way the schema changes. CI replays every
  migration onto an empty database, so a migration that does not apply cleanly
  fails the PR, then runs the pgTAP tests in `supabase/tests/`.

Every table follows the same conventions (#48), first applied to `person`:

- RLS enabled, with one policy per command checking
  `owner_id = (select auth.uid())`. The `(select …)` form is evaluated once per
  query. Team visibility is a later decision.
- `id uuid primary key default gen_random_uuid()`.
- `owner_id uuid not null default auth.uid() references auth.users on delete
  cascade`, which is how `delete-account` removes everything a user owns.
- `created_at` and `updated_at timestamptz not null default now()`;
  `updated_at` is kept current by the shared `set_updated_at()` trigger.
- A table whose rows are never edited (`activity`) drops `updated_at` and has
  no UPDATE grant.
- Hard delete. A state such as "Not now" is a column, not a hidden row.
- A calendar day is `date`, an instant is `timestamptz`. "Today" is computed
  on the device, never on the server.
- A rule every reader must agree on lives in Postgres, once (#58). Where a
  person is in their workflow and when that step is due are the computed
  fields `current_step_id(person)` and `due_on(person)`, which PostgREST
  selects as `*, current_step_id, due_on`; `complete_step` moves on by the
  same rule and refuses a step that is no longer current. The device compares
  `due_on` with its own today and never recomputes a step, so Today, the
  contact page and a future push job cannot disagree. The test fake in
  `test/features/workflows/server_rule.dart` is the only other copy; the
  pgTAP tests pin the real one.
- Default workflows are seeded once per account, ever (#59). `seed_workflows`
  writes a `workflow_seeded` row the first time and no-ops whenever that row
  exists, even after the user has deleted every workflow. The device asks on
  every workflows load and keeps no memory of having asked; the server
  decides.
- Default privileges are revoked from both `anon` and `authenticated`; only
  SELECT, INSERT, UPDATE, DELETE are granted to `authenticated`.
- Enums are Postgres enum types; a new value is a migration.
- Each table's RLS gets a pgTAP test in `supabase/tests/`. On top of that,
  `schema_rls_test.sql` fails CI if any `public` table lacks RLS or a policy,
  or `anon` holds any grant. The publishable key in `core/supabase/` is public
  by design; RLS is what stands between it and the data. A view must be
  `security_invoker`, a `security definer` function must check
  `auth.uid()` itself.

Files live in Storage buckets created by migration (#239). `avatars` is
private, one folder per user (`<uid>/…`), guarded by policies on
`storage.objects`; its size and type limits are on the bucket row. A table row
holds the path, never a URL: the device signs a URL to show it, and every
upload gets a new path, so a cached image is never stale. Objects do not
cascade with the user: `delete-account` empties the folder first.

Anything the client must not do with its own key runs in an Edge Function in
`supabase/functions/`: `delete-account`, which deletes the caller and nobody
else, and `report-bug` (#463), which only a user with
`app_metadata.bug_reporter` may call (read from the user record, not the
JWT). The user's language choice is in `user_metadata`, next to their
first name, so it follows them across devices.

Migrations reach the hosted project at merge: the Release workflow's
`database` job runs `supabase db push` on every push to `main`, after a
`--dry-run` that lists them, and the app build waits for it (#394). Done by
hand until then, a debug build made after a merge ran before its schema. The
released app keeps running on the new schema, so a migration must not break
it: `migration-guard.yaml` fails a PR that drops, renames, tightens or
deletes, or that edits an applied migration, unless it carries the
`breaking-migration` label. Edge Functions are still deployed by hand with
`supabase functions deploy`.

### Logging and error reports

`package:logging` is the only log API (#265): one `Logger('<area>')` per file
that logs, no wrapper. The level says what happened, and Sentry acts on it
through `sentry_logging`:

- `SEVERE`: a bug. A Sentry event with its stack.
- `WARNING`: an expected refusal (wrong password, rate limit). A breadcrumb and
  a searchable Sentry log.
- `INFO`: context, including the connection being down. A breadcrumb only.

`guardPeople` and `guardAuth` pick the level for every repository failure; the
`*FailureFrom` mappings stay pure. Each event also carries the routes visited
(the `router` logger), the Supabase requests (`SentryHttpClient`, query strings
dropped) and the user's id, never their email. Messages never hold names,
emails, phones, notes or titles: ids, codes and counts only. A
`PostgrestException` goes without `details`, where Postgres puts row values.

Debug and profile builds print every record to the console and send nothing
to Sentry. To check the Sentry side, `flutter run --release`.

Every build also keeps the last 200 records in memory (`LogBuffer`, #463) for
a tester's bug report. The report becomes a public GitHub issue, so this copy
is stricter than Sentry's: UUIDs become `:id`, an error keeps only its type
and code, and only a `SEVERE` keeps its stack. The screenshot goes to a
private NAS, never to GitHub (docs/superpowers/specs/2026-11-05-bug-reports-design.md).

### Push

Firebase Cloud Messaging, Android and iOS (#268); only `firebase_core` and
`firebase_messaging`, no Firebase Auth or Firestore. `Push`
(`features/notifications/data/push.dart`) is the only Firebase code.

- **Optional config.** No `firebase_options.dart`: `Firebase.initializeApp()`
  reads `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist`,
  both git-ignored. Gradle applies the Google services plugin only when the
  first exists; an Xcode build phase copies the second only when it exists.
  Without them, on the web and in tests, `Push` does nothing.
- **Tokens.** `PushScope`, around the signed-in shell, registers the token in
  the app's resolved language, only once notifications are allowed. The OS
  permission is authoritative. `register_device` (security definer) is the only
  way into `device_token` and takes a token over from another account.
  Sign-out deletes the token on the device; the session is gone by then, so
  the sender drops the row when FCM says UNREGISTERED. A tap opens Today.
- **Copy.** The server sends a localisation key, never text. The phone renders
  it from strings that `tool/push_strings.dart` generates from the `push*` ARB
  keys, every language in one file, keys suffixed with the language
  (docs/superpowers/specs/2026-10-11-notifications-design.md). Android
  release builds shrink resources, and nothing in code names these strings:
  `res/raw/push_keep.xml` keeps them (#282).
- **Settings (#270).** `notification_settings` holds one row per user; no row
  means the user hasn't answered, and Today shows its card (only where push
  works). Settings → Notifications saves each change at once. On every launch
  `PushScope` writes the device's IANA zone (`flutter_timezone`) when it moved,
  so the summary follows the user; the zone is shown, never picked.
- **The daily summary (#269). pg_cron runs `run_daily_summary()` every 15
  minutes; it posts to the `send-daily-summary` Edge Function with the `cron`
  secret key from Vault. `claim_daily_summaries` (service role only) compares
  each user's wall clock in their IANA zone with their time and days, counts
  what Today would (`due_people_count`), and claims the local day in
  `notification_sent`. So no local time becomes a stored UTC instant, DST
  needs no conversion, and nothing stale is sent. The function sends to every
  token, drops dead ones, and hands the day back when every send failed for a
  retryable reason (three attempts). Guarantee: at most one summary per user
  per local day; a crash after the claim loses that day's.
- **The month-end push (#148).** A second kind with its own switch
  (`ritual_enabled`), sent at the summary time on the first selected day of
  the close-and-plan window. `pending_ritual` is the Today card's rule in SQL.
  The app keeps `pendingRitual` over the plans it has already loaded, and
  `month_ritual_test.sql` mirrors its cases. `claim_month_rituals` claims one
  row per window, dated the month to plan. The same function runs one job per
  kind. A device lists the kinds its build has strings for
  (`device_token.push_kinds`, `pushKinds` in `device_repository.dart`) and
  gets no other: a new kind ships its strings first, then joins that list.
  `tool/push_strings.dart` writes the English text for a key a language
  lacks, so every key the sender names exists on the phone.

### Billing — RevenueCat

RevenueCat owns access, Supabase owns data (#105, #107). The RevenueCat
customer ID is the Supabase user ID: `Billing.identify` follows the signed-in
user with `logIn` / `logOut`. `features/billing/data/billing.dart` is the only
`purchases_flutter` code, and maps `CustomerInfo` to the app's `Access`. The
app checks entitlements (`personal`, `team`), never products; Team products
carry both. `featureEntitlements` in `domain/access.dart` is the one place a
feature is tied to a tier.

No copy of entitlements in Supabase until a server-side paid feature needs one
(then: a RevenueCat webhook). Gating is client-side, so it fails open: with no
key for the platform, an SDK error or no network before the first answer,
access is `Access.unchecked` and everything stays open. Nobody gets locked
out by a network error. The SDK's own cache of the customer is the only
on-device state outside the Supabase session, an exception to Online-only
(#46) that the SDK owns. Public SDK keys are committed in `billing_config.dart`;
the secret key lives in Supabase secrets only. Grants (trial, founding
testers, complimentary access) come from RevenueCat, never from an account ID
in the code (README.md → Complimentary access).

### Releases — fastlane for store uploads

The workflows build with Flutter. Fastlane only signs and talks to the
stores (#397). Each platform has its own `Gemfile` under `ios/` or `android/`,
so Ruby never reaches the project root. iOS signing comes from GitHub secrets: a
distribution `.p12` and an App Store profile, imported into `setup_ci`'s
temporary keychain. Two alternatives were ruled out. `match` needs a second repo
for one team and one app. Automatic signing in CI creates certificates on its own
and is hard to reason about. Local builds keep automatic signing, and only the CI
checkout is switched to manual. The cost is renewing the certificate and the
profile by hand once a year (README.md → Releases → iOS). Android uses the
same tool (#401): `android/fastlane/` uploads the AAB to internal testing and
promotes it, sending only the What's new text; the listing goes through its
own lane, from the Store listing workflow or Promote's `update_store_listing`
(#626).

### Not yet present, by design

A `profiles` table (the user's first name and photo
path live in auth `user_metadata` until linking users needs a profile others
can read, #238),
local persistence beyond the Supabase session, analytics.
Each will be added when the feature that needs it is built.

**Online-only** (#46). No data lives on the device beyond the Supabase session:
no cache, no sync, no offline mode. A failed request is the offline signal, not
a connectivity package. `peopleFailureFrom` and `authFailureFrom` alone decide
what is the connection (`PeopleFailure.network`, `AuthFailure.network`); a
screen that could not load shows `LoadFailed` (`core/ui/`), which says "You're
offline" for those and keeps its own title otherwise. Background auth refresh
failures are dropped at `AuthRepository.changes` (#260): the SDK retries.
