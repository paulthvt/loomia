import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/supabase/supabase_config.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/auth/data/auth_failure_mapping.dart';
import 'package:loomia/features/auth/data/captcha.dart';
import 'package:loomia/features/auth/data/captcha_solver.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Auth's side of the `supabase_flutter` boundary: only `data/` files import it.
///
/// Every method throws [AuthFailure] and nothing else, so screens never see a
/// `supabase_flutter` type. Callers pass an already-normalised email
/// (`normalizeEmail`).
class AuthRepository {
  AuthRepository(this._client, this._captcha, this._pkce);

  final SupabaseClient _client;

  /// The client's PKCE store, where the verifier of the last email waits for
  /// its link ([_sendingEmail]).
  final GotrueAsyncStorage _pkce;

  /// A Turnstile token for each email call Supabase checks (#529). Google
  /// and Apple never ask for one.
  final Captcha _captcha;

  GoTrueClient get _auth => _client.auth;

  /// On web, back to the origin the user is on (localhost, preview or live),
  /// which must be in `additional_redirect_urls`; the custom scheme is for
  /// Android and iOS only.
  String get _redirect => kIsWeb ? Uri.base.origin : SupabaseConfig.redirectUrl;

  bool get hasSession => _auth.currentSession != null;

  /// The Supabase user ID, null when signed out. Billing's customer ID.
  String? get userId => _auth.currentUser?.id;

  /// Null when signed out.
  Account? get account {
    final user = _auth.currentUser;
    if (user == null) return null;
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    return Account(
      firstName: _firstName(metadata),
      needsName: needsNameFrom(metadata),
      email: user.email ?? '',
      locale: metadata['locale'] as String?,
      appearance:
          Appearance.values.asNameMap()[metadata['theme']] ?? Appearance.system,
      onboarded: metadata['onboarded'] == true,
      businessModel: BusinessModel.parse(metadata['business_model']),
      avatarPath: metadata['avatar_path'] as String?,
      googlePicture: metadata['avatar_url'] as String?,
      bugReporter: bugReporterFrom(user.appMetadata),
      calendarView: metadata[_calendarViewKey] as String?,
    );
  }

  /// One shared subscription, so the backfill below runs once per sign-in
  /// however many listeners there are.
  late final Stream<AuthChange> changes = _auth.onAuthStateChange
      .map((state) {
        final change = switch (state.event) {
          AuthChangeEvent.signedIn => AuthChange.signedIn,
          AuthChangeEvent.signedOut => AuthChange.signedOut,
          AuthChangeEvent.passwordRecovery => AuthChange.passwordRecovery,
          AuthChangeEvent.userUpdated => AuthChange.userUpdated,
          _ => AuthChange.other,
        };
        if (change == AuthChange.signedIn) {
          _backfillFirstName(state.session?.user);
          // iOS opens OAuth in an in-app Safari view that the redirect back
          // doesn't close: Apple's form_post leaves it blank on top (#22).
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
            closeInAppWebView().ignore();
          }
        }
        return change;
      })
      .transform(
        StreamTransformer<AuthChange, AuthChange>.fromHandlers(
          handleError: (error, stack, sink) {
            switch (error) {
              // Offline, every failed background token refresh arrives here;
              // the SDK retries on its own and an invalid token arrives as
              // signedOut, so there is nothing to do.
              case AuthRetryableFetchException():
                return;
              // An email link that can't sign in: the user is told (#639).
              // The message is server copy, so only the codes go.
              case final AuthException e when isDeadLink(e):
                _log.warning('link ${e.code} ${e.statusCode}');
                sink.add(AuthChange.linkFailed);
              // Anything else still surfaces.
              default:
                sink.addError(error, stack);
            }
          },
        ),
      )
      .asBroadcastStream();

  /// Google and Apple return a name; keep it where the email flow puts it, so
  /// the greeting has one place to read from. Best effort — a failure here must
  /// never block a sign-in.
  void _backfillFirstName(User? user) {
    if (user == null) return;
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    if (_firstName(metadata).isNotEmpty) return;
    final full = _providerName(metadata);
    if (full.isEmpty) return;
    final first = full.split(' ').first;
    _auth.updateUser(UserAttributes(data: {'first_name': first})).ignore();
  }

  Future<void> signIn({required String email, required String password}) =>
      guardAuth(
        () async => _auth.signInWithPassword(
          email: email,
          password: password,
          captchaToken: await _captcha.token(),
        ),
      );

  /// [language] is the app's language code at sign-up, kept as `email_locale`
  /// so the auth emails (supabase/templates/) are written in it. A key of its
  /// own: `locale` stays null, which means "follow the system".
  Future<void> signUp({
    required String email,
    required String password,
    required String firstName,
    required String language,
  }) => _sendingEmail(
    () async => _auth.signUp(
      email: email,
      password: password,
      data: {'first_name': firstName.trim(), 'email_locale': language},
      emailRedirectTo: _redirect,
      captchaToken: await _captcha.token(),
    ),
  );

  Future<void> signInWithGoogle() => guardAuth(
    () => _auth.signInWithOAuth(OAuthProvider.google, redirectTo: _redirect),
  );

  /// The same web flow as Google, on every platform (#22). Apple's name never
  /// reaches Supabase this way, so the first run asks for it ([needsNameFrom]).
  Future<void> signInWithApple() => guardAuth(
    () => _auth.signInWithOAuth(OAuthProvider.apple, redirectTo: _redirect),
  );

  Future<void> sendPasswordReset(String email) => _sendingEmail(
    () async => _auth.resetPasswordForEmail(
      email,
      redirectTo: _redirect,
      captchaToken: await _captcha.token(),
    ),
  );

  Future<void> resendConfirmation(String email) => _sendingEmail(
    () async => _auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: _redirect,
      captchaToken: await _captcha.token(),
    ),
  );

  /// gotrue saves a new PKCE verifier before it sends each email, and keeps
  /// it when the send fails: a refused resend (429) left the link already in
  /// the inbox with nothing to match (#639). So a send the server refused
  /// puts the previous one back. A lost connection may come after the email
  /// went out, so its new verifier stays. One send at a time, or a refused
  /// one could put back a verifier older than the one that just went out.
  Future<void> _sendingEmail(Future<void> Function() send) {
    final run = _lastSend.then((_) => guardAuth(() => _keepingVerifier(send)));
    _lastSend = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _lastSend = Future.value();

  Future<void> _keepingVerifier(Future<void> Function() send) async {
    final previous = await _pkce.getItem(key: _verifierKey);
    try {
      await send();
    } on AuthException catch (e) {
      final refused =
          e is! AuthRetryableFetchException &&
          (e.statusCode?.startsWith('4') ?? false);
      if (refused) {
        if (previous == null) {
          await _pkce.removeItem(key: _verifierKey);
        } else {
          await _pkce.setItem(key: _verifierKey, value: previous);
        }
      }
      rethrow;
    }
  }

  /// gotrue's own key for it, which it doesn't export. The repository test
  /// reads it back from a real client.
  static const _verifierKey = 'supabase.auth.token-code-verifier';

  Future<void> updatePassword(String password) =>
      guardAuth(() => _auth.updateUser(UserAttributes(password: password)));

  Future<void> signOut() => guardAuth(_auth.signOut);

  /// Where sign-up and the provider backfill put it, so the greeting follows.
  Future<void> updateFirstName(String firstName) => guardAuth(
    () => _auth.updateUser(
      UserAttributes(data: {'first_name': firstName.trim()}),
    ),
  );

  /// A language code, or null to follow the system. Kept on the user so it
  /// follows them to every device.
  Future<void> updateLocale(String? locale) => guardAuth(
    () => _auth.updateUser(UserAttributes(data: {'locale': locale})),
  );

  /// Stored as `theme`; removed for [Appearance.system], like a null locale.
  Future<void> updateAppearance(Appearance appearance) => guardAuth(
    () => _auth.updateUser(
      UserAttributes(
        data: {
          'theme': appearance == Appearance.system ? null : appearance.name,
        },
      ),
    ),
  );

  /// Stored as `business_model`; removed for [BusinessModel.other], like a
  /// system appearance.
  Future<void> updateBusinessModel(BusinessModel model) => guardAuth(
    () => _auth.updateUser(
      UserAttributes(data: {'business_model': model.stored}),
    ),
  );

  /// Stored as `avatar_path`, removed for null. The file is the caller's
  /// (`swapPhoto`).
  Future<void> updateAvatarPath(String? path) => guardAuth(
    () => _auth.updateUser(UserAttributes(data: {'avatar_path': path})),
  );

  /// A `CalendarMode` name (#592). One key for the web, one for the apps:
  /// a desktop week must not change the phone's 3 days.
  static const _calendarViewKey = kIsWeb
      ? 'calendar_view_web'
      : 'calendar_view_app';

  Future<void> updateCalendarView(String view) => guardAuth(
    () => _auth.updateUser(UserAttributes(data: {_calendarViewKey: view})),
  );

  /// The first-run screen is done with, on every device.
  Future<void> markOnboarded() => guardAuth(
    () => _auth.updateUser(UserAttributes(data: {'onboarded': true})),
  );

  /// Deleting needs the secret key, so it happens in the `delete-account` Edge
  /// Function. The session is then dead server-side; sign out locally only —
  /// a server sign-out would fail on a user that no longer exists.
  Future<void> deleteAccount() => guardAuth(() async {
    await _client.functions.invoke('delete-account');
    await _auth.signOut(scope: SignOutScope.local);
  });
}

String _firstName(Map<String, dynamic> metadata) =>
    (metadata['first_name'] as String?)?.trim() ?? '';

/// The name Google sent, which the backfill copies to `first_name`. Apple's
/// web flow sends none.
String _providerName(Map<String, dynamic> metadata) =>
    (metadata['full_name'] as String? ?? metadata['name'] as String? ?? '')
        .trim();

/// No first name, and none on its way from the provider: the first run asks.
/// Checking the provider's too keeps a Google user out of that step when the
/// backfill hasn't landed yet.
bool needsNameFrom(Map<String, dynamic> metadata) =>
    _firstName(metadata).isEmpty && _providerName(metadata).isEmpty;

/// Only a literal `true`, which only the service role can write (#463).
bool bugReporterFrom(Map<String, dynamic>? appMetadata) =>
    appMetadata?['bug_reporter'] == true;

/// One for the app, so a token fetched ahead on one auth screen serves the
/// next.
final captchaProvider = Provider<Captcha>((ref) => Captcha(solveTurnstile));

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(captchaProvider),
    ref.watch(pkceStorageProvider),
  ),
);

/// The signed-in user, re-read on every auth change (sign-in, sign-out, a
/// saved name, language or appearance).
final accountProvider = Provider<Account?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  final subscription = repository.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
  return repository.account;
});

final _log = Logger('auth');
