// ignore_for_file: prefer_const_constructors

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';

void main() {
  group('occurrenceIn', () {
    test('Feb 29 in leap year returns Feb 29', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 2,
        day: 29,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(occurrenceIn(date, 2028), DateTime(2028, 2, 29));
    });

    test('Feb 29 in non-leap year clamps to Feb 28', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 2,
        day: 29,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(occurrenceIn(date, 2027), DateTime(2027, 2, 28));
    });

    test('regular date returns exact date', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(occurrenceIn(date, 2027), DateTime(2027, 3, 12));
    });
  });

  group('nextOccurrence', () {
    test('returns occurrence on the day', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(
        nextOccurrence(date, DateTime(2027, 3, 12)),
        DateTime(2027, 3, 12),
      );
    });

    test('returns this year when date is in future', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(
        nextOccurrence(date, DateTime(2027, 3, 10)),
        DateTime(2027, 3, 12),
      );
    });

    test('returns next year when date has passed', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(
        nextOccurrence(date, DateTime(2027, 3, 13)),
        DateTime(2028, 3, 12),
      );
    });
  });

  group('dateReminder', () {
    test('12 Mar ahead 3: null on 2027-03-08', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 8)), isNull);
    });

    test('12 Mar ahead 3: due on 2027-03-09', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 9)), DateTime(2027, 3, 12));
    });

    test('12 Mar ahead 3: due on 2027-03-12', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 12)), DateTime(2027, 3, 12));
    });

    test('12 Mar ahead 3: null on 2027-03-13', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 13)), isNull);
    });

    test('12 Mar ahead 0: null on 2027-03-11', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 11)), isNull);
    });

    test('12 Mar ahead 0: due on 2027-03-12', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 12)), DateTime(2027, 3, 12));
    });

    test('12 Mar ahead null: null on 2027-03-12', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: null,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 12)), isNull);
    });

    test('rollover: 2 Jan ahead 7 due on 2026-12-26', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 1,
        day: 2,
        remindAhead: 7,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2026, 12, 26)), DateTime(2027, 1, 2));
    });

    test('29 Feb ahead 0: clamped to 2027-02-28', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 2,
        day: 29,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 2, 28)), DateTime(2027, 2, 28));
    });

    test('29 Feb ahead 0: actual on 2028-02-29', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 2,
        day: 29,
        remindAhead: 0,
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2028, 2, 29)), DateTime(2028, 2, 29));
    });

    test('checked: null on 2027-03-10 after check', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        checkedFor: DateTime(2027, 3, 12),
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 10)), isNull);
    });

    test('checked: next year due on 2028-03-09', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        checkedFor: DateTime(2027, 3, 12),
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2028, 3, 9)), DateTime(2028, 3, 12));
    });

    test('later: null on 2027-03-10 when later_until = 2027-03-11', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        laterUntil: DateTime(2027, 3, 11),
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 10)), isNull);
    });

    test('later: due on 2027-03-11 when later_until = 2027-03-11', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        laterUntil: DateTime(2027, 3, 11),
        updatedAt: '',
      );
      expect(dateReminder(date, DateTime(2027, 3, 11)), DateTime(2027, 3, 12));
    });
  });

  group('dateReminder across the new year', () {
    const jan2 = PersonDate(
      id: '1',
      kind: DateKind.birthday,
      month: 1,
      day: 2,
      remindAhead: 7,
      updatedAt: '',
    );
    final doneJan2 = PersonDate(
      id: '1',
      kind: DateKind.birthday,
      month: 1,
      day: 2,
      remindAhead: 7,
      checkedFor: DateTime(2027, 1, 2),
      updatedAt: '',
    );

    test('Done for 2 Jan ahead 7: hidden on 2027-01-01', () {
      expect(dateReminder(jan2, DateTime(2027, 1, 1)), DateTime(2027, 1, 2));
      expect(dateReminder(doneJan2, DateTime(2027, 1, 1)), isNull);
    });

    test('Done for 2 Jan ahead 7: next year due on 2027-12-26', () {
      expect(dateReminder(doneJan2, DateTime(2027, 12, 25)), isNull);
      expect(
        dateReminder(doneJan2, DateTime(2027, 12, 26)),
        DateTime(2028, 1, 2),
      );
    });

    test('30 Dec ahead 7: not due on 2027-01-02, never late', () {
      const dec30 = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 12,
        day: 30,
        remindAhead: 7,
        updatedAt: '',
      );
      expect(dateReminder(dec30, DateTime(2027, 1, 2)), isNull);
    });
  });

  group('yearsAt', () {
    test('born 1986, 2026 occurrence returns 40', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        year: 1986,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(yearsAt(date, DateTime(2026, 3, 12)), 40);
    });

    test('year 2026 returns null', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        year: 2026,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(yearsAt(date, DateTime(2026, 3, 12)), isNull);
    });

    test('year 2027 returns null', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        year: 2027,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(yearsAt(date, DateTime(2026, 3, 12)), isNull);
    });

    test('no year returns null', () {
      final date = PersonDate(
        id: '1',
        kind: DateKind.birthday,
        month: 3,
        day: 12,
        remindAhead: 3,
        updatedAt: '',
      );
      expect(yearsAt(date, DateTime(2026, 3, 12)), isNull);
    });
  });
}
