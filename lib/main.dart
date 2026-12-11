import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:logging/logging.dart';
import 'package:loomia/app/app.dart';
import 'package:loomia/app/router/legacy_fragment.dart';
import 'package:loomia/core/supabase/supabase_config.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/auth/data/auth_failure_mapping.dart';
import 'package:loomia/features/bug_reports/domain/log_buffer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:sentry_logging/sentry_logging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Committed on purpose: a DSN can only send events, and ships inside every
/// binary anyway.
const _sentryDsn =
    'https://35d8f6322bf91e8d854d0d247867ab97@o4512160213499904.ingest.de.sentry.io/4512160219398224';

Future<void> main() async {
  // Paths, not `#`, so App Links and universal links can match `/invite/`
  // (#440). First, before Supabase reads the URL: an old `#/…` link moves to
  // its path, without a history entry.
  if (kIsWeb) {
    usePathUrlStrategy();
    if (legacyFragmentTarget(Uri.base) case final target?) {
      urlStrategy?.replaceState(null, '', target);
    }
  }
  // A `severe` without a stack still points at its call site, not at Sentry.
  recordStackTraceAtLevel = Level.SEVERE;
  // Every build: a bug report carries the recent lines, cleaned (#463).
  Logger.root.onRecord.listen(logBuffer.add);
  if (!kReleaseMode) {
    Logger.root.level = Level.ALL;
    Logger.root.onRecord.listen((record) {
      debugPrint(
        '${record.level.name} ${record.loggerName}: ${record.message}',
      );
      if (record.error != null) debugPrint('${record.error}');
      if (record.stackTrace != null) debugPrint('${record.stackTrace}');
    });
  }

  await SentryFlutter.init(
    (options) {
      // An empty DSN turns the SDK off: debug and profile builds report to the
      // console only. PII stays off (the default), so no email or IP is sent.
      // ponytail: web stack traces stay minified; upload source maps with
      // sentry_dart_plugin once web has testers.
      options
        ..dsn = kReleaseMode ? _sentryDsn : ''
        // Breadcrumbs from INFO, structured logs from WARNING, events from
        // SEVERE (docs/architecture.md → Logging).
        ..addIntegration(LoggingIntegration(minSentryLogLevel: Level.WARNING))
        // No tracing: without this, every request carries `sentry-trace`,
        // which the Edge Functions' CORS preflight rejects on web (#489).
        ..tracePropagationTargets.clear()
        // Signed Storage URLs carry a token in the query; PostgREST filters
        // can carry values.
        ..beforeBreadcrumb = (breadcrumb, hint) {
          breadcrumb?.data
            ?..remove('http.query')
            ..remove('http.fragment');
          return breadcrumb;
        };
    },
    appRunner: () async {
      // Restores a stored session before the first frame, so the router's
      // first redirect already knows the answer and no auth screen flashes on
      // launch.
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
        // Its own console listener would print every record a second time:
        // without hierarchical logging all loggers share the root stream.
        debug: false,
        authOptions: FlutterAuthClientOptions(pkceAsyncStorage: pkceStorage),
        // A breadcrumb per request. Failures are reported by the repository
        // guards, with more context than a status code. Release only: with
        // the SDK off (debug, empty DSN), tracePropagationTargets.clear()
        // above doesn't apply, and `sentry-trace` breaks every Edge Function
        // call from the web on CORS.
        httpClient: kReleaseMode
            ? SentryHttpClient(captureFailedRequests: false)
            : null,
      );
      // Id only, so a report can be matched to rows; never the email.
      Supabase.instance.client.auth.onAuthStateChange
          // Offline refreshes arrive as errors (#260), and so does an email
          // link that can't sign in (#639; AuthRepository.changes reports it).
          // Anything else stays uncaught and reaches Sentry.
          .handleError(
            (_) {},
            test: (e) =>
                e is AuthRetryableFetchException ||
                (e is AuthException && isDeadLink(e)),
          )
          .listen(
            (state) => Sentry.configureScope(
              (scope) => scope.setUser(switch (state.session?.user.id) {
                final id? => SentryUser(id: id),
                null => null,
              }),
            ),
          );
      runApp(const ProviderScope(child: LoomiaApp()));
    },
  );
}
