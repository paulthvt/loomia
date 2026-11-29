# Read the entitlement (#106 RevenueCat part, #107) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app knows, on Android, iOS and web, which RevenueCat entitlements the signed-in user has, so founding testers can be granted and #110 can gate on it. Nothing is gated yet.

**Architecture:** New feature `lib/features/billing/`. `domain/access.dart` is the app's vocabulary (entitlements, the feature → entitlement map, `Access`). `data/billing.dart` is the only `purchases_flutter` code: configures the SDK lazily, follows the Supabase user (`logIn` / `logOut`), maps `CustomerInfo` to `Access`, and never throws. `accessProvider` exposes it; the signed-in shell keeps it alive so a user's RevenueCat customer exists from their first launch (needed to grant them from the dashboard).

**Tech Stack:** Flutter 3.47, flutter_riverpod 3 (no codegen), purchases_flutter ^12.0.0.

**Spec:** `docs/superpowers/specs/2026-11-29-subscriptions-revision-design.md`, epic #105, issues #106 and #107.

## Global Constraints

- RevenueCat owns access, Supabase owns data. The RevenueCat app user ID is the Supabase user ID. No entitlement copy in Supabase.
- The app checks entitlements, never products. Entitlement identifiers: `personal`, `team`.
- One map, feature → entitlement. Moving a feature between tiers is one line.
- Nothing in the app knows a specific account (no tester IDs in code).
- Public SDK keys are committed (they are public). No RevenueCat secret key anywhere in the repo.
- New dependency needs its reason in a pubspec comment.
- Imports: `package:loomia/...`; Material from `package:material_ui/material_ui.dart`.
- Fail open: when access can't be checked (no key, SDK error, offline first launch), the user keeps full access. Gating is client-side and bypassable; accepted in #105.
- No UI copy in this plan, so no ARB changes.
- Run `dart format .`, `flutter analyze` (No issues found!), `flutter test` before each commit.

## Review Focus

1. **Offline or SDK failure on launch**: `identify` returns `Access.unchecked` and logs at `info`, never throws, never shows a locked state. Test in Task 2.
2. **Another account on the same device**: after sign-out and sign-in as someone else, the provider emits that user's access, never the previous user's. Test in Task 3.
3. **No key for the platform** (web before a web config, desktop, tests): SDK never configured, `Access.unchecked`. Test in Task 2.
4. **Unknown entitlement in the dashboard** (a typo, a future tier): ignored, no crash. Test in Task 2.
5. **Lifetime grant** (founding testers): `expirationDate` null, so `personal` active and `trialEndsAt` null. Test in Task 2.

---

### Task 0: RevenueCat project (Paul, by hand, no code)

Needed before Task 2 can ship real keys; Tasks 1 to 3 can be built and tested without it.

- [ ] Create the RevenueCat project "Loomia".
- [ ] Entitlements `personal` and `team`. No products, no offerings yet (those come with the stores, after the SIRET).
- [ ] Apps: Play Store app `app.loomia`, App Store app `app.loomia` (no in-app purchase key yet), and a web config. Try **RevenueCat Billing with a Stripe sandbox** (or the Test Store) for web. Then grant yourself a promotional `personal` entitlement and check that the web key returns it. If it does not, leave the web key empty: web stays `Access.unchecked` until Paddle.
- [ ] Hand the three public keys (`goog_…`, `appl_…`, web) to the implementer.

### Task 1: Access, the app's vocabulary

**Files:**
- Create: `lib/features/billing/domain/access.dart`
- Test: `test/features/billing/domain/access_test.dart`

**Interfaces:**
- Produces:
  - `enum Entitlement { personal, team }` (names equal the RevenueCat identifiers).
  - `enum Feature { edit }`: adding and editing anything; #110 reads it.
  - `const Map<Feature, Entitlement> featureEntitlements = {Feature.edit: Entitlement.personal};`
  - `class Access { const Access(this.entitlements, {this.trialEndsAt}); final Set<Entitlement> entitlements; final DateTime? trialEndsAt; bool allows(Feature feature); static const unchecked = Access({Entitlement.personal, Entitlement.team}); static const none = Access({}); }` with value equality (`==` and `hashCode` over both fields), so Riverpod skips equal emissions.

- [ ] **Step 1: Write the failing tests**

```dart
test('personal allows edit', () {
  expect(const Access({Entitlement.personal}).allows(Feature.edit), isTrue);
});
test('no entitlement does not allow edit', () {
  expect(Access.none.allows(Feature.edit), isFalse);
});
test('unchecked allows every feature', () {
  for (final f in Feature.values) {
    expect(Access.unchecked.allows(f), isTrue);
  }
});
test('every feature has an entitlement', () {
  expect(featureEntitlements.keys.toSet(), Feature.values.toSet());
});
test('equal access compares equal', () {
  expect(
    Access({Entitlement.personal}, trialEndsAt: DateTime.utc(2027)),
    Access({Entitlement.personal}, trialEndsAt: DateTime.utc(2027)),
  );
});
```

- [ ] **Step 2: Run `flutter test test/features/billing/domain/access_test.dart`.** Expected: FAIL (file missing).
- [ ] **Step 3: Implement `access.dart`** per the Interfaces block. `allows` is `entitlements.contains(featureEntitlements[feature])`. Doc comment on the map: the one place tiers are decided (#105 decision 2).
- [ ] **Step 4: Run the test.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(billing): access and the feature → entitlement map`.

### Task 2: Billing, the only RevenueCat code

**Files:**
- Modify: `pubspec.yaml` (add `purchases_flutter: ^12.0.0` with comment: "Subscriptions on Play, the App Store and the web through one SDK (#105). RevenueCat owns access; the customer ID is the Supabase user ID.")
- Modify: `ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` and `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved` (both, from an Xcode/`flutter build ios` resolve; a stale one crashes Xcode 26)
- Create: `lib/features/billing/data/billing_config.dart`
- Create: `lib/features/billing/data/billing.dart`
- Modify: `docs/architecture.md` (new `### Billing — RevenueCat` under Decisions, before `### Releases`)
- Test: `test/features/billing/data/billing_test.dart`

**Interfaces:**
- Consumes: Task 1's `Access`, `Entitlement`.
- Produces:
  - `abstract final class BillingConfig { static const android = '…'; static const ios = '…'; static const web = '…'; }` with Task 0's keys, or `''` until they exist. Doc comment like `SupabaseConfig`: public, committed on purpose; the secret key lives in Supabase secrets only.
  - `Access accessFrom(CustomerInfo info)` (top-level, in `billing.dart`).
  - `class Billing { Billing({String? apiKey}); Future<Access> identify(String? userId); Stream<Access> get changes; }`
  - `final billingProvider = Provider<Billing>((ref) => Billing());`

Behaviour:
- `apiKey` defaults to the platform's key: `kIsWeb` web, iOS ios, Android android, anything else `''`. Empty key: SDK off, `identify` returns `Access.unchecked`, `changes` is empty.
- `identify(userId)`: first call with a user configures `Purchases.configure(PurchasesConfiguration(key)..appUserID = userId)`. Later calls `Purchases.logIn(userId)`. `null` calls `Purchases.logOut()` only when configured and not anonymous (`Purchases.isAnonymous`), and returns `Access.unchecked`. Returns `accessFrom(customerInfo)`. Any exception: log `info` on `Logger('billing')`, return `Access.unchecked`.
- `changes`: `Purchases.addCustomerInfoUpdateListener` mapped through `accessFrom`, as a broadcast stream; nothing until configured.
- `accessFrom`: active entitlements whose identifier matches an `Entitlement` name (others ignored). `trialEndsAt` is the `personal` entitlement's `expirationDate` (parsed with `DateTime.parse`, kept UTC) when its `store` is `Store.promotional` or its `periodType` is `PeriodType.trial`, else null. Lifetime (null expiration): null.

- [ ] **Step 1: Write the failing tests** for `accessFrom` with `CustomerInfo.fromJson` fixtures (build a minimal JSON helper in the test file), and for `Billing(apiKey: '')`:

```dart
test('lifetime promotional personal: personal, no trial end', ...);   // expirationDate null, store PROMOTIONAL
  // expect(access, const Access({Entitlement.personal}));
test('30-day promotional personal: trial ends at its expiration', ...);
  // expect(access.trialEndsAt, DateTime.utc(2027, 1, 1, 12));
test('paid team subscription carries both entitlements', ...);         // active: personal + team, store PLAY_STORE, NORMAL
  // expect(access, const Access({Entitlement.personal, Entitlement.team}));
test('unknown entitlement is ignored', ...);                          // active: personal + 'pro'
  // expect(access.entitlements, {Entitlement.personal});
test('expired entitlement gives no access', ...);                     // only in `all`, not in `active`
  // expect(access, Access.none);
test('no key: identify answers unchecked without the SDK', () async {
  expect(await Billing(apiKey: '').identify('user-1'), Access.unchecked);
});
```

- [ ] **Step 2: Run `flutter test test/features/billing/data/billing_test.dart`.** Expected: FAIL.
- [ ] **Step 3: `flutter pub add purchases_flutter:^12.0.0`**, add the pubspec comment, implement `billing_config.dart` and `billing.dart` per Behaviour.
- [ ] **Step 4: Run the test.** Expected: PASS.
- [ ] **Step 5: Platform check.** `flutter build apk --debug` and `flutter build web` succeed. On a Mac, `flutter build ios --no-codesign` succeeds and both `Package.resolved` files show the RevenueCat package. Android needs no manifest change: the SDK brings the BILLING permission, and `launchMode` is already `singleTop`.
- [ ] **Step 6: Architecture entry.** Cover: RevenueCat owns access, Supabase owns data. Customer ID is the Supabase user ID. `billing.dart` is the only SDK code. Entitlements, never products. One map in `access.dart`. Fail open, accepted because gating is client-side (#105). The SDK's own cache is the only on-device state, an exception to Online-only (#46) owned by the SDK. Also add `billing` to the Directory map if features are listed there.
- [ ] **Step 7: Commit** `feat(billing): read RevenueCat entitlements` (with `Refs #107`).

### Task 3: accessProvider, following the signed-in user

**Files:**
- Modify: `lib/features/auth/data/auth_repository.dart` (add `String? get userId => _auth.currentUser?.id;`)
- Modify: `test/features/auth/fake_auth_repository.dart` (settable `String? userId`)
- Create: `lib/features/billing/presentation/access_provider.dart`
- Create: `test/features/billing/fake_billing.dart`
- Modify: `test/app/app_harness.dart` (optional `FakeBilling? billing` parameter, `billingProvider.overrideWithValue(billing ?? FakeBilling())`)
- Modify: `lib/app/shell/app_shell.dart` (keep `accessProvider` alive while signed in: `ref.listen(accessProvider, (_, _) {})` with a comment "creates the RevenueCat customer on first launch so access can be granted from the dashboard; #110 reads it")
- Modify: `README.md` (section "Complimentary access": RevenueCat dashboard → Customers → search the Supabase user ID (Supabase dashboard → Authentication → Users) → Grant entitlement `personal`, duration Lifetime for founding testers, or an end date. The user must have opened the app once.)
- Test: `test/features/billing/presentation/access_provider_test.dart`

**Interfaces:**
- Consumes: `Billing.identify`, `Billing.changes`, `billingProvider` (Task 2); `accountProvider`, `authRepositoryProvider`.
- Produces:
  - `final userIdProvider = Provider<String?>(...)`: watches `accountProvider` (so it recomputes on every auth change), returns `ref.read(authRepositoryProvider).userId`. Equal values don't notify, so access follows only real account switches.
  - `final accessProvider = StreamProvider<Access>(...)`: yields `await billing.identify(ref.watch(userIdProvider))`, then `yield* billing.changes`.
  - `class FakeBilling implements Billing`: `Access next` (what `identify` returns, default `Access.unchecked`); `final identified = <String?>[]`; `void push(Access a)` emits on `changes`.

- [ ] **Step 1: Write the failing tests** (ProviderContainer, `FakeAuthRepository`, `FakeBilling`):

```dart
test('signed in: identifies the Supabase user and exposes their access', ...);
  // auth.userId = 'u1'; billing.next = Access({personal})
  // expect(await container.read(accessProvider.future), Access({personal}));
  // expect(billing.identified, ['u1']);
test('an update from RevenueCat replaces the access', ...);
  // billing.push(Access.none) → accessProvider emits Access.none
test('switching accounts identifies the new user, not the old one', ...);
  // u1 then signOut (userId null, emit change) then u2 sign-in
  // expect(billing.identified, ['u1', null, 'u2']); final value is u2's access
test('an account edit does not identify again', ...);
  // same userId, account name changes, emit change → identified stays ['u1']
```

- [ ] **Step 2: Run `flutter test test/features/billing/presentation/access_provider_test.dart`.** Expected: FAIL.
- [ ] **Step 3: Implement** `userId` on both repositories, `access_provider.dart`, `FakeBilling`, the harness override, the shell listen, and the README section.
- [ ] **Step 4: Run `flutter test`** (whole suite, the harness changed). Expected: all pass, goldens unchanged.
- [ ] **Step 5: Device check** with Task 0's keys, on an Android debug build: sign in, and the customer with your Supabase user ID appears in the RevenueCat dashboard. Grant `personal` lifetime, relaunch, and a debug `print` (removed before commit) or the Flutter inspector shows `Access({personal})`.
- [ ] **Step 6: Commit** `feat(billing): follow the signed-in user in RevenueCat` (with `Closes #107`).

## Not in this plan

Trial Edge Function (#108), export (#109), read-only (#110), paywall (#111), stores (#106 rest, #115). Privacy policy naming RevenueCat as a processor (#114) must land before the public launch: the testers' user IDs reach RevenueCat from this plan on.
