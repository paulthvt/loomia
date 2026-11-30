import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:loomia/features/calendar/presentation/week_view.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The phone's title row holds about 150 dp (#562): short titles.
void main() {
  setUpAll(() => initializeDateFormatting());

  final en = lookupAppLocalizations(const Locale('en'));
  final fr = lookupAppLocalizations(const Locale('fr'));
  final today = DateTime(2026, 11, 27);

  test('the month: no year when it is the current one', () {
    expect(monthTitle(en, DateTime(2026, 11), today), 'November');
    expect(monthTitle(fr, DateTime(2026, 11), today), 'novembre');
    expect(monthTitle(en, DateTime(2027, 1), today), 'January 2027');
    expect(monthTitle(fr, DateTime(2025, 12), today), 'décembre 2025');
  });

  List<DateTime> days(DateTime first, int count) => [
    for (var i = 0; i < count; i++)
      DateTime(first.year, first.month, first.day + i),
  ];

  test('a range within one month names the month once', () {
    expect(weekTitle(en, days(DateTime(2026, 11, 10), 3)), 'Nov 10–12');
    expect(weekTitle(fr, days(DateTime(2026, 11, 10), 3)), '10–12 nov.');
  });

  test('a range across months names both, across years the years too', () {
    expect(weekTitle(en, days(DateTime(2026, 11, 30), 3)), 'Nov 30 – Dec 2');
    expect(weekTitle(fr, days(DateTime(2026, 11, 30), 3)), '30 nov. – 2 déc.');
    expect(
      weekTitle(en, days(DateTime(2026, 12, 30), 7)),
      'Dec 30, 2026 – Jan 5, 2027',
    );
  });
}
