import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_harness.dart';
import 'features/auth/fake_auth_repository.dart';
import 'features/calendar/fake_event_repository.dart';
import 'features/contacts/fake_activity_repository.dart';
import 'features/contacts/fake_people_repository.dart';
import 'features/workflows/fake_event_workflow_repository.dart';
import 'features/workflows/fake_workflow_repository.dart';
import 'load_fonts.dart';
import 'sample_book.dart';

/// Store listing screenshots: the whole app — navigation, account button — on
/// a sample book, every screen on every device in every app language. Written
/// to `build/store/<device>/<language>/`, numbered in listing order, never
/// compared. Skipped unless asked for:
///
///   flutter test test/store_screenshots_test.dart --dart-define=STORE_SCREENSHOTS=true
///
/// The dates follow the clock, so the header shows the day it ran.
void main() {
  // Logical size and pixel ratio. Play takes phone and both tablets (sides
  // within 2:1); desktop is for the web. The App Store wants exact device
  // sizes and scales them down for smaller devices: iPhone 6.9" and iPad 13",
  // uploaded by the Store listing workflow (upload_listing in
  // ios/fastlane/Fastfile).
  const devices = {
    'phone': (Size(360, 640), 3.0), // 1080×1920, bottom bar
    'tablet-7': (Size(600, 960), 2.0), // 1200×1920, icon rail
    'tablet-10': (Size(1280, 800), 2.0), // 2560×1600, sidebar
    'desktop': (Size(1440, 900), 2.0), // 2880×1800, sidebar
    'iphone-6.9': (Size(440, 956), 3.0), // 1320×2868, bottom bar
    'ipad-13': (Size(1032, 1376), 2.0), // 2064×2752, icon rail
  };
  final screens = {
    'today': Routes.today,
    'contacts': Routes.contacts,
    'contact': Routes.contactLocation('marie'),
    'calendar': Routes.calendar,
  };

  setUpAll(loadAppFonts);

  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    for (final MapEntry(key: device, value: (size, ratio)) in devices.entries) {
      for (final (index, MapEntry(key: screen, value: path))
          in screens.entries.indexed) {
        testWidgets('$device $language $screen', skip: !_store, (tester) async {
          final activities = FakeActivityRepository(sampleHistory(language));
          final container = await pumpLoomia(
            tester,
            size: size,
            pixelRatio: ratio,
            people: FakePeopleRepository(sampleBook(language))
              ..activities = activities,
            activities: activities,
            events: FakeEventRepository(sampleEvents(language)),
            workflows: FakeWorkflowRepository(sampleWorkflows(language)),
            eventWorkflows: FakeEventWorkflowRepository(
              sampleEventWorkflows(language),
            ),
            auth: FakeAuthRepository()
              ..session = true
              ..account = Account(
                firstName: 'Pauline',
                email: 'pauline@example.com',
                locale: language,
                appearance: Appearance.light,
              ),
          );
          container.read(routerProvider).go(path);
          await tester.pumpAndSettle();

          final png = await tester.runAsync(() async {
            final image = await captureImage(
              find.byType(MaterialApp).evaluate().single,
            );
            return image.toByteData(format: ui.ImageByteFormat.png);
          });
          File('build/store/$device/$language/${index + 1}_$screen.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
    }
  }
}

const _store = bool.fromEnvironment('STORE_SCREENSHOTS');
