# Loomia

A cross-platform productivity app for people who run their business on
relationships: contacts, follow-ups, customers, prospects, team activity and
personal goals — all pointed at one question: **"What should I do today?"**

Current state: design system, auth (Supabase), localisation (EN/FR) and a Today
screen on sample data. No product data model yet.

## Platforms

| Platform | Status |
| --- | --- |
| Android | supported |
| iOS | supported |
| Web | supported, treated as a first-class responsive desktop app |

## Requirements

- Flutter 3.50 / Dart 3.14, the version pinned in `.fvmrc` (CI reads it too).
  With [fvm](https://fvm.app): `fvm install`, then prefix commands with `fvm`
  (`fvm flutter run`) and point the IDE's Flutter SDK at `.fvm/flutter_sdk`.
- pub.dev as the package host. A `PUB_HOSTED_URL` pointing at a mirror rewrites
  every entry in `pubspec.lock`, which CI rejects: unset it for this project.

## Running

```bash
flutter pub get
flutter run                 # current device
flutter run -d chrome       # web
```

### Auth and Supabase

The Supabase project URL and publishable key are committed in
`lib/core/supabase/supabase_config.dart` — the publishable key is public by
design and Row Level Security is the boundary. Nothing to configure locally.

Email confirmation, password recovery and Google sign-in return to
`io.supabase.loomia://login-callback/`. On web there is no custom scheme, so the
project's **Site URL** is where those links land: set it to the origin you
develop on and run web on a fixed port (`flutter run -d chrome --web-port 5000`).
Both that origin and the custom scheme must be listed under allowed redirect
URLs, or Supabase silently falls back to the Site URL.

Those project settings (email confirmations, minimum password length, the
Google and Apple providers, Site URL, redirect URLs) live in
`supabase/config.toml`, not in the dashboard.

### Sign in with Apple

The web flow on every platform, like Google (#22): Supabase's callback,
`https://cskjeqspecsyqioietrj.supabase.co/auth/v1/callback`, behind the
Services ID `app.loomia.signin`. Apple sends no name this way, so the first run
asks for one. Everything is under team `378X654D2A`.

One-time setup, in [Certificates, IDs & Profiles](https://developer.apple.com/account/resources/identifiers/list):

1. Identifiers → `app.loomia` → tick **Sign In with Apple** → Save. Don't add
   the entitlement to `Runner.entitlements`: the web flow doesn't use it.
   Changing the App ID can invalidate the App Store profile: if Profiles shows
   it *Invalid*, regenerate it and replace `IOS_APPSTORE_PROFILE` (iOS below),
   or the next TestFlight upload fails at signing.
2. Identifiers → **+** → Services IDs → `app.loomia.signin`, then
   **Configure** Sign In with Apple: primary App ID `app.loomia`, domain
   `cskjeqspecsyqioietrj.supabase.co`, return URL the callback above.
3. Keys → **+** → Sign In with Apple, configured with `app.loomia`. Download
   the `.p8` (only once) into the password manager and note its Key ID.
   Never commit it, never a GitHub secret.

The secret Supabase needs is a JWT signed with that key, valid 180 days at
most. Generate it, then store its expiry date for the weekly
"Apple secret expiry" workflow, which fails 30 days before:

```bash
cd ios && bundle exec fastlane apple_auth_secret key:<path/to/AuthKey.p8> key_id:<Key ID>
# prints the secret, then the gh variable set APPLE_AUTH_SECRET_EXPIRES … line to run
```

Then push it with `config push` (next section), both provider secrets set.
Every 6 months, when the workflow warns: the lane again, the printed
`gh variable set`, and `config push`.

### Database and project config

Needs the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started)
and a running Docker (or Podman) engine.

```bash
supabase db start                           # local Postgres with every migration applied
supabase migration new <name>               # new file in supabase/migrations/
supabase db reset                           # re-apply everything from scratch
```

The app always talks to the hosted project; the local database is for writing
and testing migrations.

Migrations reach the hosted project by themselves: on every push to `main`,
the Release workflow's `database` job runs `supabase db push --dry-run`, then
`supabase db push`, before any build (#394). It needs two repository secrets:
`SUPABASE_ACCESS_TOKEN` (a personal access token, Account → Access Tokens)
and `SUPABASE_DB_PASSWORD` (the project's database password). The
"Migration guard" check fails a PR whose new migration would break the
released app (a drop, a rename, `set not null`, a column type, `truncate`,
`delete from`) or that edits an applied one; the `breaking-migration` label
lets the planned second step of a two-release change through.

The rest stays by hand after a merge (one-off `supabase login` and
`supabase link --project-ref cskjeqspecsyqioietrj` first):

```bash
supabase functions deploy                   # every function in supabase/functions/
supabase config diff                        # config.toml vs hosted, read-only
SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET=... SUPABASE_AUTH_EXTERNAL_APPLE_SECRET=... \
  BREVO_SMTP_LOGIN=... BREVO_SMTP_KEY=... TURNSTILE_SECRET_KEY=... supabase config push
```

`config push` shows each change and asks before writing it. `config.toml`
references these secrets through those variables, so set them all before
pushing: Google's is in Google Cloud Console, Apple's comes from
`fastlane apple_auth_secret` (Sign in with Apple above), the Brevo login
and SMTP key (not the API key) are in Brevo under Settings → SMTP & API, and
the Turnstile secret is on the Loomia widget in Cloudflare → Turnstile. None
is in this repo.

With `[auth.captcha]` on, every email sign-up, sign-in, reset and resend needs
a Turnstile token (#529). A build older than the one that sends it can no
longer sign in with email; Google and Apple are unaffected.

### Auth emails

Sign-up confirmations, password resets and the "password changed" notice go
out through Brevo's SMTP relay from `Loomia <hello@getloomia.app>` (#119); the
DKIM, DMARC and Brevo code records for `getloomia.app` are in Cloudflare DNS.
Free plan: 300 emails a day; `[auth.rate_limit] email_sent` caps auth at 50 an
hour.

Brevo's "authorized IP addresses" filter must stay **off** (Settings →
Security): Supabase sends from addresses it doesn't publish, so a filter
blocks every email and sign-up fails with "Error sending confirmation email"
(a 500). The SMTP key is the only guard, so rotate it if it ever leaks.

The templates are `supabase/templates/*.html`, English and French in each file
(the one exception to Weblate, below). French is picked from the Settings
language (`locale`), else the language saved at sign-up (`email_locale`).
`test/supabase/email_templates_test.dart` checks both languages and *tu*.

Locally, `supabase start` would send through Brevo too. To read the emails in
Mailpit (`http://127.0.0.1:54324`) instead:

```bash
SUPABASE_AUTH_EMAIL_SMTP_ENABLED=false supabase start
```

### Push notifications

Android and iOS only, through Firebase Cloud Messaging. Firebase is optional:
without its two config files the app builds and runs, and push is off. Neither
file is committed (`.gitignore`).

One-time setup:

1. In the [Firebase console](https://console.firebase.google.com), a project
   with an Android app `app.loomia` and an iOS app `app.loomia`.
2. Download `google-services.json` to `android/app/` and
   `GoogleService-Info.plist` to `ios/Runner/`.
3. iOS: in the Apple Developer account, an APNs auth key (`.p8`), uploaded to
   Firebase → Project settings → Cloud Messaging. The Push Notifications
   capability is already in `ios/Runner/Runner.entitlements`.
4. Release builds: `gh secret set GOOGLE_SERVICES_JSON < android/app/google-services.json`.

Checking a phone: sign in on a build with the files, tap Turn on on Today's
card (or Settings → Notifications) and allow notifications, then in Studio
`select platform, locale, last_seen_at from device_token`. A test push from
Firebase → Messaging to that token, tapped, opens Today.

The push copy is the `push*` keys of the ARB files. The phone renders it, from
`android/app/src/main/res/values/push_strings.xml` and
`ios/Runner/Localizable.strings`. Both are generated by
`dart run tool/push_strings.dart`, run on Weblate's pull request.

The daily summary and the month-end push are sent by the `send-daily-summary`
Edge Function, which pg_cron calls every 15 minutes. After a change to either,
`supabase functions deploy send-daily-summary` once the merge has pushed the
migrations (Release → `database`), from a checkout of up-to-date `main`: the
CLI deploys the code it runs in, and answers "No change found" when that is
an older branch.
Once, on the hosted project:

1. Firebase → Project settings → Service accounts → *Generate new private
   key*, then
   `supabase secrets set FCM_SERVICE_ACCOUNT="$(cat service-account.json)"`
   and delete the file.
2. Dashboard → Project settings → API keys: a new secret key named `cron`.
3. `supabase db push`, `supabase functions deploy send-daily-summary`.
4. In the SQL editor (the values never go in a migration):

   ```sql
   select vault.create_secret(
     'https://<project-ref>.supabase.co/functions/v1/send-daily-summary',
     'send_daily_summary_url');
   select vault.create_secret('sb_secret_…', 'send_daily_summary_key');
   ```

Checking a summary: with a registered phone, set Settings → Notifications to
a quarter hour a few minutes ahead, today selected, have someone due on Today,
and wait for that run. `select * from cron.job_run_details order by start_time
desc limit 5`, `net._http_response` and the function's logs show each run.
`delete from notification_sent where owner_id = '<id>'` to try again the same
day.

### Error reporting

Release builds send uncaught errors to [Sentry](https://sentry.io) (Flutter
project, free plan). The DSN is committed in `lib/main.dart`: it can only send
events. Debug and profile builds send nothing. PII is off: no email, no IP.

Web stack traces are minified until source maps are uploaded (not set up yet).

### Bug reports from testers

A tester whose account has `app_metadata.bug_reporter` taps the version in
Settings seven times; a bug button then floats over every screen (drag it
onto the ✕ to hide it). A report becomes an issue labelled `bug-report` on
this repo; its screenshot goes to the NAS, behind a sign-in (#463). One-time
setup:

1. NAS: WebDAV Server over HTTPS with a trusted certificate, a shared folder
   `loomia-bug-reports`, a user `loomia-bugs` with read/write on that folder
   only, and read on it for your own account.
2. GitHub: a fine-grained token on `paulthvt/loomia` with Issues read/write;
   create the `bug-report` label.
3. `supabase secrets set GITHUB_ISSUES_TOKEN=… NAS_WEBDAV_URL=https://…/loomia-bug-reports NAS_WEBDAV_USER=loomia-bugs NAS_WEBDAV_PASSWORD=…`,
   then `supabase functions deploy report-bug` from an up-to-date `main`.
4. Allowlist a tester in the SQL editor:
   `update auth.users set raw_app_meta_data = raw_app_meta_data || '{"bug_reporter": true}' where email = '…';`
   It reaches the app at the next token refresh (up to an hour) or sign-in.

### Complimentary access

Founding testers (every account created before the public launch) get the
Personal plan free for life; complimentary access for anyone else works the
same way, with an end date or lifetime (#105, #108). Nothing in the app or
the database knows who they are: RevenueCat holds the grant.

1. The person signs in once on the app, so their RevenueCat customer exists.
2. Copy their user ID: Supabase dashboard → Authentication → Users → the row's
   UID.
3. RevenueCat dashboard → Customers → paste the UID → open the customer →
   Entitlements → **Grant**: `personal`, duration **Lifetime** for a founding
   tester (or an end date).
4. It reaches the app at its next launch (RevenueCat does not push dashboard changes to an open app).

## Checks

```bash
dart format .
flutter analyze
flutter test
```

### Golden tests

`test/previews_test.dart` renders every `@Preview` and compares it against a PNG
in `test/goldens/`. Pixels are compared on Linux only, so a local `flutter test`
on macOS or Windows never catches a visual change — CI does. The PNGs must come
from CI too: never commit goldens generated on your machine.

When a preview changes on purpose (or a new `@Preview` is added to the test's
list), regenerate from the pushed branch:

```bash
gh workflow run CI --ref <branch> -f update-goldens=true
gh run list --workflow CI --branch <branch> --event workflow_dispatch --limit 1
gh run watch <run-id>
rm test/goldens/*.png   # drop stale files for renamed or removed previews
gh run download <run-id> -n goldens -D test/goldens
```

Open the PNGs and check them before committing — `--update-goldens` accepts
whatever renders. When the PR's CI fails on a golden, the diff images are in the
run's `golden-failures` artifact.

The committed goldens are English. To check that longer translations still fit,
render the previews in another app language:

```bash
flutter test test/previews_test.dart --dart-define=GOLDEN_LOCALE=fr
```

The PNGs land in `build/review/goldens_fr/` on any OS; nothing is compared and
`test/goldens/` is untouched. Sample data stays English, only the UI copy
switches.

### App icons

Every launcher icon, the favicon and the web icons are rendered from one
geometry by `tool/brand/icons.sh` (needs `rsvg-convert`). Android 8.0+ draws the
same mark as a vector, `drawable/ic_launcher_foreground.xml`; the in-app
wordmark paints it in `lib/core/ui/loomia_wordmark.dart`. Change all three
together — the source is `design/loomia.figcraft`, page `Archive · Logo
exploration`, E5b.

The same script writes the Play Store listing images to `store/play/` (512 px
icon, 1024×500 feature graphic), uploaded with the Play listing by the Store
listing workflow (Releases → Store listing).

Store screenshots show the whole app — navigation, account button — on a
sample book, in every app language: `phone` (1080×1920), `tablet-7`
(1200×1920) and `tablet-10` (2560×1600) for Play, `desktop` (2880×1800) for
the web, `iphone-6.9` (1320×2868) and `ipad-13` (2064×2752) for the App Store,
uploaded by the Store listing workflow (Releases → Store listing):

```bash
flutter test test/store_screenshots_test.dart --dart-define=STORE_SCREENSHOTS=true
```

They land in `build/store/<device>/<language>/`, numbered in listing order, and
every release attaches them as `store-screenshots.zip`. The devices and
screens are in the test.

## Design file

The mockups live in [`design/loomia.figcraft`](design/loomia.figcraft), a
[FigCraft](https://github.com/storytold/figcraft) file stored in Git LFS.

Pages: `00 · Foundations & brand` (palette, type, spacing, logo, the Horizon
direction), `00 · Components`, then one page per area: `01 · Today`,
`02 · Calendar`, `03 · Contacts`, `04 · Goals`, `05 · Settings &
notifications`. Each starts with the area's Horizon screens (mobile light and
dark, then desktop), followed by one section per issue, named
`<Topic> — #<issue>`. Below the `Archive` divider: the screens from before
Horizon (September to November 2026, the old look, kept for their flows) and
the direction, palette and logo explorations. Put a new section on its area's
page, not in the archive; add a page for a new area.

**Set-up, once per machine**

```bash
brew install --cask figcraft
```

Take `figcraft-cli` from the same [release](https://github.com/storytold/figcraft/releases/latest)
as the app (`figcraft-cli-<version>-macos-universal.zip`) and put it on your
`PATH`. Then:

```bash
git lfs install                # once; see below if it refuses
git lfs pull                   # downloads design/loomia.figcraft
open -a FigCraft --args --control 47800 design/loomia.figcraft
claude mcp add --scope user figcraft -- figcraft-cli mcp --attach 47800
```

If `git lfs install` stops with "Hook already exists" (the graphify hooks),
don't use `--force`, it would replace them: add the two lines
`git lfs update --manual` prints to `post-checkout` and `post-commit`, right
after `#!/bin/sh` (the graphify part exits early), and create `pre-push` and
`post-merge` as it shows. `pre-push` is what uploads the file.

CI checks out the LFS pointer only; nothing in the build reads the file.

**Editing: one person at a time**

The file is a zip and can't be merged, so it is `lockable` (`.gitattributes`)
and checked out read-only until you lock it. Two branches that both change it
conflict, and the second has to redraw its boards on top of the first. So:

1. Lock, then start from the latest `main` (the lock doesn't refresh your
   checkout):

   ```bash
   git lfs lock design/loomia.figcraft \
     && git fetch origin \
     && git switch -c chore/<issue>-<slug>-mockup origin/main \
     && git lfs pull
   ```

2. Open (or reload) that copy in FigCraft, edit, save. Before committing,
   delete the version history (File → Version history): FigCraft autosaves a
   full copy every 30 minutes, which took the file to 77 MB, and Git already
   keeps every version.
3. Commit the file alone in its own PR, opened before the code that implements
   it, so the lock is held for minutes, not for a feature's review.
4. Unlock once that PR is merged into `main`, or once it is dropped:
   `git lfs unlock design/loomia.figcraft`. `git lfs locks` shows who holds it.

If the file changed by accident, `git checkout -- design/loomia.figcraft`.

## Translations

English lives in `lib/l10n/app_en.arb` and is the source of truth. Every other
language is translated in [Weblate](https://weblate.thevenot.me/projects/loomia/)
and arrives as a pull request.

- **Adding a string:** add the key *and its description* to `app_en.arb`. The
  description is what the translator reads — a key without one gets translated
  blind. Weblate picks up the merge to `main` and Gemini translates it, marked
  *Needs editing*. A string needing edit is still written to the ARB, so review
  it before merging.
- **Reviewing:** in Weblate. Approve or fix each string; the glossary and the
  project instructions hold the terms and the tone. Weblate opens (or updates)
  one pull request, `chore(l10n): sync translations`, from `weblate-loomia-app`.
  `.github/workflows/weblate-pr.yaml` regenerates the push copy on it after
  every Weblate push; merge it when CI is green.
- **Removing or renaming a string:** in `app_en.arb` only. Weblate picks
  up the change from `main`, and its "Cleanup translation files" add-on
  drops the old key from the other languages; `flutter gen-l10n` ignores it
  until then. Editing another `app_xx.arb` conflicts with Weblate's unpushed
  commits and locks the component, so the CI check "Translations come from
  Weblate" fails any pull request but Weblate's that touches one.
- **Fixing a translation:** in Weblate, not in the ARB. Weblate force-pushes
  `weblate-loomia-app`, so a commit added there by hand is lost.
- **Auth emails** are the one exception: their English and French live in
  `supabase/templates/` (Running → Auth emails), since Weblate only handles
  the ARB files. A new language there means editing the templates.
- **Adding a language:** in Weblate, *Start new translation*. The app supports
  it with no code change — `supportedLocales` is generated from the files
  present.
- **Register:** Loomia is an assistant, so it speaks informally wherever the
  language distinguishes — French says *tu* (*ton, ta, tes*, « Consulte »),
  never *vous*. The rule is in the Weblate project instructions and the Gemini
  engine's style; `test/l10n/french_register_test.dart` fails a pull request
  that slips back to *vous*. Imperatives have no marker word, so check them in
  review.

Weblate reaches the repository through its GitHub App, installed on this
repository only. `GEMINI_API_KEY` is now used only by the release notes
(`tool/release_notes.dart`): a free-tier key from
[Google AI Studio](https://aistudio.google.com/apikey), no billing. The models
are a list at the top of `tool/gemini.dart`; a 429, 500 or 503 is retried on
the next model for about two minutes.

Generated Dart (`lib/l10n/app_localizations*.dart`) is not committed. Run
`flutter gen-l10n` after changing an ARB file, or just `flutter run`.

## Videos

Tutorial videos of the real app, one MP4 and SRT per video and language,
made by one command (#692, #695):

```bash
tool/video/build.sh          # every language in video/
tool/video/build.sh fr       # one
```

Output in `build/video/<lang>/<video>.mp4` and `<video>.srt` (`today`,
`followUp`, `addSomeone`, `nextStep`, `message`, `knowThem`, `workflows`, `afterEvent`, `changeWorkflow`, `import`, `planEvent`, `tasks`, `goals`, `team`). Needs `uv`,
`ffmpeg`, `effectcraft-cli` 0.27.0 (`brew install effectcraft-cli`; alpha, so
the script refuses another version until its pin moves) and Flutter (`FLUTTER=.fvm/flutter_sdk/bin/flutter`
picks the pinned one). Runs in a minute or two once the voice model is there.

- **Narration**: `video/narration_<lang>.arb`, a line per scene; keys
  starting with `text` are on screen only (`text<Video>Title` the intro of
  each video, `textOutro` the outro).
  Spoken by Qwen3-TTS (`tool/video/tts.py`) as a clone of
  `video/voices/<lang>.wav`; `video/voices.json` gives the reference text
  and `say`, words rewritten for the voice only (Loomia is read "Loumia"
  in French). Lines are cached in `build/video/cache`: only changed ones are
  spoken again.
- **App**: `test/video_test.dart`, one test per video, plays the scenes on
  the sample book
  (`test/sample_book.dart`, English or French), each held as long as its
  line, and pipes the frames to ffmpeg. The clock is pinned
  (`_day`, Wednesday October 14, 2026): a rebuild shows the same dates
  whatever day it runs. The app reads the time through `clock.now()`, never
  `DateTime.now()`, so `withClock` reaches it.
- **Intro and outro**: `tool/video/brand.py`, built headless with EffectCraft
  from engine commands: the hero gradient, the mark, Plus Jakarta Sans.
- **Music**: `video/music.json` names the track, downloaded into
  `build/video/cache` on the first run and never committed (this repo is
  public); ducked under the voice.

The first run downloads the voice model (about 4 GB) and the music. Behind
a proxy that re-signs TLS, Python needs the system's certificates:

```bash
security find-certificate -a -p /Library/Keychains/System.keychain \
  /System/Library/Keychains/SystemRootCertificates.keychain > /tmp/ca.pem
SSL_CERT_FILE=/tmp/ca.pem REQUESTS_CA_BUNDLE=/tmp/ca.pem tool/video/build.sh
```

Once downloaded, `HF_HUB_OFFLINE=1` skips the model check.

## Releases

yeet keeps a Release PR open on `main` (`.yeet.yaml`). Versions are calendar
versions, `YYYY.MM.MICRO`: `2026.10.1` is the first release of October 2026,
tagged `v2026.10.1`. Merging the PR tags the version, builds a signed AAB and
APK, publishes a GitHub **pre-release** with the APK and web build, and uploads
the AAB to Play **internal testing** (`.github/workflows/release.yaml`).
Fastlane does both Play steps, the upload and Promote below
(`android/fastlane/Fastfile`, run from `android/`), with the
`PLAY_SERVICE_ACCOUNT_JSON` secret. To run a lane by hand, set that variable,
then once `bundle config set --local path vendor/bundle && bundle install`
(Homebrew's Ruby can't take the gems itself), and
`bundle exec fastlane promote tag:... track:...`. The same goes for `ios/`.

Who each channel is for, what a release and a promote change on each store,
and the road to a public launch: [docs/releases.md](docs/releases.md).

Every release starts there. To ship one further, promote the same build — no
rebuild:

```bash
gh workflow run Promote -f tag=v2026.10.1 -f track=alpha        # closed testing
gh workflow run Promote -f tag=v2026.10.1 -f track=production   # also marks the GitHub release final
```

Promote from the workflow only, never from the Play Console or App Store
Connect, so the GitHub pre-release flags keep matching what users get.
Production needs a closed test first on a personal developer account (12
testers opted in for 14 days).

The same command moves the iOS build, in its own job (`ios/fastlane/Fastfile`,
lane `promote`), so one store failing leaves the other alone:

| Track | Play | iOS |
| --- | --- | --- |
| `alpha` | closed testing | TestFlight group **External testers** |
| `beta` | open testing | TestFlight group **External testers** |
| `production` | live within hours; web live; GitHub release final | submitted for App Store review, live by itself once approved (hours to days) |
| `web` | untouched (only the web version goes live) | skipped |

The first build of each version waits for Beta App Review before external
testers get it. Production renames the version open in App Store Connect to
the tag, attaches the build with the listing text from `main` and What's New
from `release-notes.json` (deliver leaves it out on the app's first version), and stops
with "Already submitted" if that version is already in review. Created by hand
once: the **External testers** group (TestFlight → External Testing), and
*Pricing and Availability* (free).

versionCode (and, with iOS, CFBundleVersion) comes from the tag:
`year*10000 + month*100 + micro`, so `v2026.10.1` is `20261001`. Tags before
2026.10 are semver (`0.11.0` is `1100`); `v2026.10.0` is only yeet's starting
point, never a release.

yeet runs as a GitHub App, so the Release PR gets CI (required on `main`): an
App on this account, installed on this repository only, with Contents and Pull
requests read and write and no webhook. Store its client ID and a private key:

```bash
gh variable set YEET_APP_ID --body "<client id>"
gh secret set YEET_APP_PRIVATE_KEY < <app>.private-key.pem
```

### Web

The web build follows the same path on Cloudflare (`wrangler.jsonc`, a Worker
with static assets only). Each release uploads a version tagged with the
release, served at the `internal` preview URL
(`https://internal-loomia.<account>.workers.dev`) but not live. Promote to
`production` makes that exact version live on `app.getloomia.app`; `web`
makes only the web version live, leaving Play and the App Store as they are
(`gh workflow run Promote -f tag=<tag> -f track=web`). Rolling back is
`npx wrangler rollback`.

`app.getloomia.app` also serves the files that let an installed app open
invite links (`web/.well-known/`, #440): Android and iOS read them from the
live domain only, so a change there needs a promote to take effect.

Auth links from the preview URL land on the live site: it is not in
`additional_redirect_urls`, so Supabase falls back to the Site URL.

### Release notes

`tool/release_notes.dart` turns the Features, Bug Fixes and Performance entries
of the release body into short store notes in every app language, with one
Gemini call (same `GEMINI_API_KEY`). They are attached to the GitHub release as
`release-notes.json`, at most 500 characters per language (Play's limit), and
that file is the only source: the internal testing upload and every Promote
send the same text.

A promotion that skips versions on the target track rewrites the notes from
every release since the one there (`tool/combine_notes.sh`, #687): Promote's
`notes_since` is that tag, and on production it defaults to the latest
release. The combined notes replace `release-notes.json`, and
`release-notes-since.txt` records which tag they start from.

To change the wording, run Promote with `dry_run` first (with the same
`notes_since`), read the notes in the run summary, then replace the asset and
promote with the same inputs:

```bash
gh workflow run Promote -f tag=v2026.12.8 -f track=alpha -f notes_since=v2026.12.2 -f dry_run=true
gh release download v2026.12.8 -p release-notes.json   # edit it, then
gh release upload v2026.12.8 release-notes.json --clobber
```

Notes already combined from the same tag are kept, and so are notes replaced
by hand when production picks the tag itself; an explicit `notes_since` that
differs rewrites them. A Gemini failure at release time ships without notes.
At promote time, a Gemini failure or a span with nothing user-facing stops
the run; `notes_since=<the tag>` ships the attached notes as they are.

### One-time setup

1. **Upload key.** Keep `upload.jks` and its passwords in a password manager,
   never in the repo. Play App Signing holds the real app key, so a lost upload
   key can be reset from the Play Console.

   ```bash
   keytool -genkeypair -v -keystore upload.jks -alias upload \
     -keyalg RSA -keysize 2048 -validity 10000
   ```

2. **Play Console app.** Create the app with package `app.loomia` (permanent
   once created) and keep Play App Signing on. The API cannot publish the first
   build, so upload one by hand: put the key in `android/` with an
   `android/key.properties` (both git-ignored),

   ```properties
   storeFile=upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   run `flutter build appbundle --release --build-number=1`, then upload
   `build/app/outputs/bundle/release/app-release.aab` to **Internal testing** and
   roll it out. Delete both files afterwards.

3. **Service account.** In a Google Cloud project, enable the *Google Play
   Android Developer API*, create a service account and download a JSON key. In
   Play Console → *Users and permissions*, invite its email with release
   permissions (testing tracks and production) on the app, plus *Manage store
   presence* for the Store listing workflow.

4. **Secrets.**

   ```bash
   base64 -i upload.jks | gh secret set ANDROID_KEYSTORE_BASE64
   gh secret set ANDROID_KEYSTORE_PASSWORD
   gh secret set ANDROID_KEY_ALIAS --body upload
   gh secret set ANDROID_KEY_PASSWORD
   gh secret set PLAY_SERVICE_ACCOUNT_JSON < service-account.json
   ```

5. **Cloudflare.** Create an API token from the *Edit Cloudflare Workers*
   template, limited to your account and the `getloomia.app` zone, then:

   ```bash
   gh secret set CLOUDFLARE_API_TOKEN
   gh secret set CLOUDFLARE_ACCOUNT_ID   # dashboard → Workers & Pages, right column
   ```

   The Worker must exist before a version can be uploaded to it, so deploy once
   by hand: `flutter build web --release && npx wrangler deploy`.

   The Worker's domains are the `routes` in `wrangler.jsonc`. Releases don't
   apply them; after changing the list, run `npx wrangler triggers deploy`
   (logged in with `npx wrangler login`; it needs a `build/web` folder, even
   an empty one). Cloudflare creates the DNS record and certificate. Moving
   to another domain: add it to `routes` and deploy the triggers, update
   `site_url` and `additional_redirect_urls` in `supabase/config.toml` and
   `supabase config push`, then replace the old domain with a proxied DNS
   record and a 301 Redirect Rule to the new one, path and query kept, so
   links and installed web apps keep working.

### iOS

The `ios` job of the Release workflow sends the same tag, with the same build
number, to **TestFlight**, for internal testers. Notes come from the English
entry of `release-notes.json`. Flutter builds the IPA, and fastlane
(`ios/fastlane/Fastfile`) signs and uploads it. Locally, Xcode's automatic
signing with team `378X654D2A` stays as it is; only CI switches to manual
signing. The PR check `Build ios` compiles without signing.

One-time setup, all in the Loomia team:

1. **App Store Connect API key.** In *Users and Access → Integrations*, create
   a team key with the **App Manager** role. Download the `.p8` (only once):

   ```bash
   gh secret set ASC_KEY_ID --body "<key id>"
   gh secret set ASC_ISSUER_ID --body "<issuer id>"
   base64 -i AuthKey_<key id>.p8 | gh secret set ASC_KEY_P8
   ```

2. **Distribution certificate.** In Xcode → Settings → Accounts → the team →
   *Manage Certificates* → **+** → *Apple Distribution*. Then in Keychain
   Access, export it with its private key as a `.p12` with a password:

   ```bash
   base64 -i distribution.p12 | gh secret set IOS_DISTRIBUTION_P12
   gh secret set IOS_DISTRIBUTION_P12_PASSWORD
   ```

3. **App Store profile.** In the developer portal, under *Profiles* → **+** →
   *App Store Connect*, choose App ID `app.loomia` and the certificate from
   step 2, and download it:

   ```bash
   base64 -i Loomia_App_Store.mobileprovision | gh secret set IOS_APPSTORE_PROFILE
   ```

4. **Firebase,** for push (#275): `gh secret set GOOGLE_SERVICE_INFO_PLIST <
   GoogleService-Info.plist`. Without it, the build has no push.

The certificate and the profile expire after a year. Before then, renew
both (steps 2 and 3) and replace the three secrets; an expired one fails the
`Signing` step and blocks no other platform. The first build of each version
reaches internal testers once Apple has processed it, usually in a few
minutes.

#### Store listing

The App Store listing lives in the repo: text in
`ios/fastlane/metadata/<en-US|fr-FR>/`, review contact and notes in
`metadata/review_information/`, categories and copyright beside them, the age
rating in `ios/fastlane/rating_config.json`. The Play listing too: title and
short description in `android/fastlane/metadata/android/<en-US|fr-FR>/`, the
full description is the App Store's, icon and feature graphic from
`store/play/`. `test/store_listing_test.dart` checks both stores' length
limits, *tu* in French and the no-MLM wording on every PR. Edit the files,
merge, then send them with a release's screenshots:

```bash
gh workflow run "Store listing" -f tag=<tag>                               # both stores
gh workflow run "Store listing" -f tag=<tag> -f store=play -f dry_run=true # check only
```

On the App Store it edits the version App Store Connect has open ("Prepare
for Submission"). On Play the listing is shared by every track, production
included, so users see it at once; `dry_run` has Play validate the edit
without publishing. Neither uploads a build or submits for review. A
screenshot set missing a device or language is refused rather than replacing
the live one. Run it after changing the listing, or after a release whose
screenshots should replace the current ones, or tick `update_store_listing`
on Promote: it dry-runs both listings before any build moves (nothing moves
if that fails), uploads Play's after the Play promotion, and on production
submits the App Store screenshots with the build. TestFlight tracks leave the
App Store listing alone.
Secrets, once: `gh secret set` for `ASC_DEMO_USER` and `ASC_DEMO_PASSWORD`
(the demo account the reviewer signs in with) and `ASC_REVIEW_PHONE` (the
contact Apple calls). The repo is public, so none of them is a file.

**App Privacy** ("nutrition labels") is answered by hand in App Store
Connect: its API needs an Apple ID session, not the key. The answers are in
`docs/superpowers/specs/2026-11-01-app-store-listing-design.md` → App
Privacy; change them when a processor or a stored field changes.

## Tracking work

Work is tracked on the
[Loomia project board](https://github.com/users/paulthvt/projects/2). Every change
starts as an issue there.

1. Pick (or create) an issue on the board — that number is the ticket.
2. Branch off `main`: `feature/<issue>-<slug>`, `fix/<issue>-<slug>`,
   `chore/<issue>-<slug>` — e.g. `feature/21-today-screen`.
3. Open the PR with a Conventional Commit title and fill the **Ticket** section
   with `Closes #<issue>` so merging moves the card to Done.

## Architecture (short version)

```
lib/
  main.dart            # entry point, ProviderScope
  app/                 # app shell: root widget, router, theme
  core/                # cross-feature primitives (layout, constants, utils)
  features/<feature>/  # one folder per product area
```

Inside a feature:

```
features/contacts/
  presentation/   # widgets, screens, view state
  domain/         # entities and business rules
  data/           # repositories, API/DB access, DTOs
```

Layers are created **only when a feature needs them**. A feature that is pure UI
has just `presentation/`.

See [docs/architecture.md](docs/architecture.md) for the reasoning and the
conventions.

## Adding a feature

1. `mkdir -p lib/features/<name>/presentation`
2. Add the screen(s). Read colours/spacing from the theme, never hard-code them.
3. Add the path to `lib/app/router/routes.dart` and a `GoRoute` in
   `lib/app/router/app_router.dart`.
4. Add state with Riverpod providers next to the code that uses them
   (`presentation/` for UI state, `domain/` for business logic).
5. Add `domain/` and `data/` only when there is real logic or I/O.
6. Add tests under `test/features/<name>/`, mirroring the `lib/` path.
