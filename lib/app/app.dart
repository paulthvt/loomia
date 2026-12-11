import 'package:feedback/feedback.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/launch_splash.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/auth/presentation/captcha_host.dart';
import 'package:loomia/features/auth/presentation/link_failed_notice.dart';
import 'package:loomia/features/bug_reports/presentation/bug_report_overlay.dart';
import 'package:loomia/features/bug_reports/presentation/bug_report_sheet.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Application root: wires router + theme. Keep this widget free of any
/// feature logic.
class LoomiaApp extends ConsumerWidget {
  const LoomiaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(accountProvider.select((a) => a?.locale));
    final appearance = ref.watch(
      accountProvider.select((a) => a?.appearance ?? Appearance.system),
    );
    return MaterialApp.router(
      // A product name is not translated, so there is no appTitle key.
      title: 'Loomia',
      debugShowCheckedModeBanner: false,
      // Generated from the ARB files present, so a new locale needs no edit here.
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The user's choice from Settings; null follows the system.
      locale: locale == null ? null : Locale(locale),
      routerConfig: ref.watch(routerProvider),
      // Built once for the app's lifetime, so it plays on cold start only.
      // The region is the status bar default for screens without an AppBar
      // (Today); without it the splash's light icons outlive the splash.
      builder: (context, child) => AnnotatedRegion(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        // Bug reports (#463). Inside the MaterialApp, so Loomia's sheet sees
        // the app's theme; the panel adds its own Localizations, so it gets
        // the app's delegates and locale too.
        child: BetterFeedback(
          theme: AppTheme.feedback(Theme.of(context).colorScheme),
          darkTheme: AppTheme.feedback(Theme.of(context).colorScheme),
          localizationsDelegates: localizationsDelegates,
          localeOverride: Localizations.localeOf(context),
          feedbackBuilder: bugReportSheet,
          child: BugReportOverlay(
            child: LaunchSplash(
              child: CaptchaHost(child: LinkFailedNotice(child: child!)),
            ),
          ),
        ),
      ),
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (appearance) {
        Appearance.system => ThemeMode.system,
        Appearance.light => ThemeMode.light,
        Appearance.dark => ThemeMode.dark,
      },
    );
  }
}
