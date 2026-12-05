import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/contacts/presentation/reminder_sheet.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

String _written(DateTime day) =>
    (day.year == today().year
            ? DateFormat.MMMMEEEEd('en')
            : DateFormat.yMMMMEEEEd('en'))
        .format(day);

bool _selected(WidgetTester tester, String chip) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, chip)).selected;

void main() {
  Future<List<DateTime>> pump(WidgetTester tester, DateTime value) async {
    final changes = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Scaffold(
          body: ReminderDayField(
            label: 'When',
            value: value,
            onChanged: changes.add,
          ),
        ),
      ),
    );
    return changes;
  }

  testWidgets('Today first (#486), the day written under the chips', (
    tester,
  ) async {
    final tomorrow = addDays(today(), 1);
    await pump(tester, tomorrow);

    final chips = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .map((chip) => (chip.label as Text).data)
        .toList();
    expect(chips, [
      'Today',
      'Tomorrow',
      'In 3 days',
      'In a week',
      'In 2 weeks',
      'Pick a day',
    ]);
    expect(_selected(tester, 'Tomorrow'), isTrue);
    expect(find.text(_written(tomorrow)), findsOneWidget);
  });

  testWidgets('a chip gives its day', (tester) async {
    final changes = await pump(tester, today());
    expect(_selected(tester, 'Today'), isTrue);

    await tester.tap(find.text('In a week'));
    await tester.tap(find.text('In 2 weeks'));

    expect(changes, [addDays(today(), 7), addDays(today(), 14)]);
  });

  testWidgets('a day no chip has, or a late one, selects Pick a day', (
    tester,
  ) async {
    for (final day in [addDays(today(), 5), addDays(today(), -2)]) {
      await pump(tester, day);
      expect(_selected(tester, 'Pick a day'), isTrue);
      expect(_selected(tester, 'Today'), isFalse);
    }
  });
}
