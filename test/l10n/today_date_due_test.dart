import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/l10n/app_localizations.dart';

void main() {
  test('todayDateDue: today, tomorrow, then in N days (#682)', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    expect(l10n.todayDateDue('Bob', 0), 'Bob today');
    expect(l10n.todayDateDue('Bob', 1), 'Bob tomorrow');
    expect(l10n.todayDateDue('Bob', 3), 'Bob in 3 days');
  });
}
