import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/team/domain/check_in.dart';
import 'package:loomia/features/team/presentation/check_in_items.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';

final _l10n = AppLocalizationsEn();
final _today = DateTime(2026, 10, 8);

String _reason({DateTime? talked, required DateTime joined, DateTime? added}) {
  final [row] = checkIns([
    Person(
      id: 'a',
      name: 'Camille',
      stage: Stage.team,
      stageSince: joined,
      createdAt: added ?? DateTime(2025),
      lastContactOn: talked,
    ),
  ], _today);
  return checkInReason(_l10n, row);
}

/// The chip of a quiet row, [days] quiet, as shown.
Future<String> _chip(WidgetTester tester, int days) async {
  final [header, body] = checkInItems(
    _l10n,
    [
      (
        person: Person(
          id: 'a',
          name: 'A',
          stage: Stage.team,
          stageSince: DateTime(2025),
        ),
        reason: CheckInReason.quiet,
        since: DateTime(2025),
        days: days,
      ),
    ],
    onOpen: (_) {},
    onCheckIn: (_) {},
    onNotNow: (_) async => true,
  );
  expect(header, isA<SectionHeader>());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: body),
    ),
  );
  return tester.widget<DateChip>(find.byType(DateChip)).label;
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('quiet reasons: talked, never since joining, never since added', () {
    expect(
      _reason(joined: DateTime(2025), talked: DateTime(2026, 7, 12)),
      'You last talked on July 12',
    );
    expect(
      _reason(joined: DateTime(2026, 8, 3), added: DateTime(2026, 8, 1)),
      'Nothing is logged since they joined on August 3',
    );
    expect(
      _reason(joined: DateTime(2019, 3, 4), added: DateTime(2026, 9, 3)),
      'Nothing is logged since you added them on September 3',
    );
  });

  testWidgets('the chip counts whole months', (tester) async {
    expect(await _chip(tester, 30), 'Quiet a month');
    expect(await _chip(tester, 59), 'Quiet a month');
    expect(await _chip(tester, 60), 'Quiet 2 months');
  });

  group('a catch-up card', () {
    late List<String> calls;

    Future<void> pump(WidgetTester tester) async {
      calls = [];
      final [_, body] = checkInItems(
        _l10n,
        [
          (
            person: Person(
              id: 'a',
              name: 'Camille',
              stage: Stage.team,
              stageSince: DateTime(2025),
            ),
            reason: CheckInReason.quiet,
            since: DateTime(2025),
            days: 30,
          ),
        ],
        onOpen: (_) {},
        onCheckIn: (person) => calls.add('checkIn(${person.id})'),
        onNotNow: (people) async {
          calls.add('notNow(${people.map((p) => p.id).join()})');
          return false;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: body),
        ),
      );
    }

    testWidgets('catch up ring opens the sheet and never fills', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.byTooltip('Add to history'));
      await tester.pumpAndSettle();

      expect(calls, ['checkIn(a)']);
      expect(find.byType(ActionItem), findsOneWidget);
      final ring = tester.widget<TickRing>(find.byType(TickRing));
      expect(ring.selected, isFalse);
      expect(ring.draws, isFalse);
    });

    testWidgets('Not now is in the menu; the stage is a badge', (tester) async {
      await pump(tester);
      expect(find.text('Team'), findsNothing);
      expect(find.byIcon(Icons.group_outlined), findsOneWidget);

      await tester.tap(find.byTooltip(RegExp('^More for ')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      expect(calls, ['notNow(a)']);
    });
  });
}
