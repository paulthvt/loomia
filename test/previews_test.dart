import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/shell/shell_preview.dart';
import 'package:loomia/app/theme/theme_preview.dart';
import 'package:loomia/core/ui/tag_preview.dart';
import 'package:loomia/core/ui/ui_preview.dart';
import 'package:loomia/features/calendar/presentation/calendar_preview.dart';
import 'package:loomia/features/contacts/presentation/contacts_preview.dart';
import 'package:loomia/features/goals/presentation/goals_preview.dart';
import 'package:loomia/features/messages/presentation/messages_preview.dart';
import 'package:loomia/features/notifications/presentation/notifications_preview.dart';
import 'package:loomia/features/onboarding/presentation/first_run_preview.dart';
import 'package:loomia/features/today/presentation/today_preview.dart';
import 'package:loomia/features/workflows/presentation/workflows_preview.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'load_fonts.dart';

/// Every `@Preview`, rendered at its preview size and compared against a
/// committed PNG in `goldens/`.
///
/// The previews are their own apps — `flutter widget-preview start` builds each
/// function directly — so a missing localization delegate or a layout assertion
/// only shows up here: no shipped screen goes through these builders.
///
/// Pixels are compared on Linux only. Antialiasing differs per OS, and the
/// committed PNGs come from CI (see the `update-goldens` input in ci.yaml).
/// Elsewhere the previews still have to render without an exception.
///
/// Locale review: `flutter test test/previews_test.dart
/// --dart-define=GOLDEN_LOCALE=fr` renders every preview in that language and
/// writes the PNGs to `build/review/goldens_fr/` instead of comparing them, on
/// any OS. For eyeballing long translations; never commit them.
const reviewLocale = String.fromEnvironment('GOLDEN_LOCALE');

void main() {
  final previews = <String, (Size, Widget Function())>{
    'today_mobile_light': (const Size(390, 844), todayMobileLight),
    'today_mobile_dark': (const Size(390, 844), todayMobileDark),
    'today_desktop_light': (const Size(1440, 900), todayDesktopLight),
    'today_desktop_dark': (const Size(1440, 900), todayDesktopDark),
    'today_empty_light': (const Size(390, 844), todayEmptyLight),
    'today_all_done_mobile_light': (
      const Size(390, 844),
      todayAllDoneMobileLight,
    ),
    'today_all_done_mobile_dark': (
      const Size(390, 844),
      todayAllDoneMobileDark,
    ),
    'today_all_done_desktop_light': (
      const Size(1440, 900),
      todayAllDoneDesktopLight,
    ),
    'today_all_done_desktop_dark': (
      const Size(1440, 900),
      todayAllDoneDesktopDark,
    ),
    'today_events_mobile_light': (const Size(390, 844), todayEventsMobileLight),
    'today_nudge_mobile_light': (const Size(390, 844), todayNudgeMobileLight),
    'today_catch_up_mobile_light': (
      const Size(390, 844),
      todayCatchUpMobileLight,
    ),
    'notifications_mobile_light': (
      const Size(390, 844),
      notificationsMobileLight,
    ),
    'notifications_mobile_dark': (
      const Size(390, 844),
      notificationsMobileDark,
    ),
    'notifications_off_dark': (const Size(390, 844), notificationsOffDark),
    'notifications_permission_off_light': (
      const Size(390, 844),
      notificationsPermissionOffLight,
    ),
    'notifications_ritual_light': (
      const Size(390, 844),
      notificationsRitualLight,
    ),
    'notifications_plan_reminder_light': (
      const Size(390, 200),
      notificationsPlanReminderLight,
    ),
    'calendar_mobile_light': (const Size(390, 844), calendarMobileLight),
    'calendar_mobile_dark': (const Size(390, 844), calendarMobileDark),
    'calendar_desktop_light': (const Size(1440, 900), calendarDesktopLight),
    'calendar_month_folded_light': (
      const Size(390, 844),
      calendarMonthFoldedLight,
    ),
    'calendar_month_folded_large_text_light': (
      const Size(390, 844),
      calendarMonthFoldedLargeTextLight,
    ),
    'calendar_three_days_light': (const Size(390, 844), calendarThreeDaysLight),
    'calendar_week_light': (const Size(390, 844), calendarWeekLight),
    'calendar_week_large_text_light': (
      const Size(390, 844),
      calendarWeekLargeTextLight,
    ),
    'calendar_week_desktop_light': (
      const Size(1440, 900),
      calendarWeekDesktopLight,
    ),
    'event_mobile_light': (const Size(390, 844), eventMobileLight),
    'event_mobile_dark': (const Size(390, 844), eventMobileDark),
    'event_done_mobile_light': (const Size(390, 844), eventDoneMobileLight),
    'event_report_mobile_light': (
      const Size(390, 1740),
      eventReportMobileLight,
    ),
    'report_view_light': (const Size(390, 844), reportViewLight),
    'task_mobile_light': (const Size(390, 844), taskMobileLight),
    'task_mobile_dark': (const Size(390, 844), taskMobileDark),
    'goals_mobile_light': (const Size(390, 844), goalsMobileLight),
    'goals_mobile_dark': (const Size(390, 844), goalsMobileDark),
    'goals_desktop_light': (const Size(1440, 900), goalsDesktopLight),
    'goals_empty_light': (const Size(390, 844), goalsEmptyLight),
    'goals_plan_light': (const Size(390, 844), goalsPlanLight),
    'goals_plan_dark': (const Size(390, 844), goalsPlanDark),
    'goals_plan_desktop_light': (const Size(1440, 900), goalsPlanDesktopLight),
    'goals_close_light': (const Size(390, 844), goalsCloseLight),
    'goals_review_all_light': (const Size(390, 844), goalsReviewAllLight),
    'goals_review_some_light': (const Size(390, 844), goalsReviewSomeLight),
    'contacts_mobile_light': (const Size(390, 844), contactsMobileLight),
    'contacts_mobile_dark': (const Size(390, 844), contactsMobileDark),
    'contact_mobile_light': (const Size(390, 844), contactMobileLight),
    'contact_photo_mobile_light': (
      const Size(390, 844),
      contactPhotoMobileLight,
    ),
    'contact_mobile_dark': (const Size(390, 844), contactMobileDark),
    'customer_mobile_light': (const Size(390, 844), customerMobileLight),
    'team_member_mobile_light': (const Size(390, 844), teamMemberMobileLight),
    'contact_dates_mobile_light': (
      const Size(390, 844),
      contactDatesMobileLight,
    ),
    'date_sheet_light': (const Size(390, 844), dateSheetLight),
    'contacts_desktop_light': (const Size(1440, 900), contactsDesktopLight),
    'first_run_name_light': (const Size(390, 844), firstRunNameLight),
    'first_run_company_light': (const Size(390, 844), firstRunCompanyLight),
    'first_run_people_light': (const Size(390, 844), firstRunPeopleLight),
    'workflows_list_light': (const Size(390, 844), workflowsListLight),
    'workflow_editor_light': (const Size(390, 844), workflowEditorLight),
    'workflow_editor_repeating_light': (
      const Size(390, 844),
      workflowEditorRepeatingLight,
    ),
    'workflow_step_light': (const Size(390, 844), workflowStepLight),
    'message_templates_light': (const Size(390, 844), messageTemplatesLight),
    'message_sheet_light': (const Size(390, 844), messageSheetLight),
    'message_sheet_pick_light': (const Size(390, 844), messageSheetPickLight),
    'message_template_editor_light': (
      const Size(390, 844),
      messageTemplateEditorLight,
    ),
    'event_workflow_editor_light': (
      const Size(390, 844),
      eventWorkflowEditorLight,
    ),
    'components_light': (const Size(420, 2000), uiComponentsLight),
    'components_dark': (const Size(420, 2000), uiComponentsDark),
    'tags_light': (const Size(420, 640), tagsLight),
    'tags_dark': (const Size(420, 640), tagsDark),
    'tokens_colour_light': (const Size(420, 900), colourTokensLight),
    'tokens_colour_dark': (const Size(420, 900), colourTokensDark),
    'tokens_type_light': (const Size(420, 900), typeRampLight),
    'tokens_type_dark': (const Size(420, 900), typeRampDark),
    'tokens_spacing': (const Size(420, 700), spacingTokens),
    'tokens_components_light': (const Size(420, 760), componentsLight),
    'tokens_components_dark': (const Size(420, 760), componentsDark),
    'nav_bar_light': (const Size(390, 120), navBarLight),
    'nav_bar_dark': (const Size(390, 120), navBarDark),
    'sidebar_desktop_light': (const Size(264, 900), sidebarDesktopLight),
    'sidebar_rail_light': (const Size(104, 900), sidebarRailLight),
  };

  setUpAll(loadAppFonts);

  if (reviewLocale.isNotEmpty) {
    if (!AppLocalizations.supportedLocales.contains(Locale(reviewLocale))) {
      throw ArgumentError.value(
        reviewLocale,
        'GOLDEN_LOCALE',
        'not an app locale',
      );
    }
    autoUpdateGoldenFiles = true;
  }

  for (final MapEntry(key: name, value: (size, preview)) in previews.entries) {
    testWidgets(name, (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // The previews' MaterialApps follow the device language.
      if (reviewLocale.isNotEmpty) {
        tester.platformDispatcher.localesTestValue = [Locale(reviewLocale)];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      }

      await tester.pumpWidget(preview());
      // Photos decode outside the fake clock.
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          await precacheImage((element.widget as Image).image, element);
        }
      });
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Local renders (RENDER_PREVIEWS=1) are for visual checking only, never
      // commit them. Only CI-generated goldens (Linux) are committed.
      if (reviewLocale.isNotEmpty) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../build/review/goldens_$reviewLocale/$name.png'),
        );
      } else if (Platform.isLinux ||
          Platform.environment['RENDER_PREVIEWS'] == '1') {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      }
    });
  }
}
