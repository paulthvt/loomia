import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/calendar/domain/dates_on.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';

void main() {
  group('datesOn', () {
    test('12 Mar shows on 2027-03-12 and 2020-03-12', () {
      final person = Person(
        id: '1',
        name: 'Alice',
        stage: Stage.customer,
        stageSince: DateTime(2020),
        dates: [
          PersonDate(
            id: 'd1',
            kind: DateKind.birthday,
            month: 3,
            day: 12,
            remindAhead: 3,
            updatedAt: DateTime.now().toIso8601String(),
          ),
        ],
      );

      final on2027 = datesOn([person], DateTime(2027, 3, 12));
      expect(on2027, hasLength(1));
      expect(on2027.first.person.id, '1');
      expect(on2027.first.date.month, 3);
      expect(on2027.first.date.day, 12);

      final on2020 = datesOn([person], DateTime(2020, 3, 12));
      expect(on2020, hasLength(1));
      expect(on2020.first.person.id, '1');
      expect(on2020.first.date.month, 3);
      expect(on2020.first.date.day, 12);
    });

    test('29 Feb shows on 2027-02-28 only and on 2028-02-29 only', () {
      final person = Person(
        id: '1',
        name: 'Bob',
        stage: Stage.customer,
        stageSince: DateTime(2020),
        dates: [
          PersonDate(
            id: 'd1',
            kind: DateKind.birthday,
            month: 2,
            day: 29,
            remindAhead: 0,
            updatedAt: DateTime.now().toIso8601String(),
          ),
        ],
      );

      // 2027 is not a leap year, Feb 29 clamped to Feb 28
      final on2027Feb28 = datesOn([person], DateTime(2027, 2, 28));
      expect(on2027Feb28, hasLength(1));
      expect(on2027Feb28.first.date.month, 2);
      expect(on2027Feb28.first.date.day, 29);

      // Should NOT show on 2027-02-27
      final on2027Feb27 = datesOn([person], DateTime(2027, 2, 27));
      expect(on2027Feb27, isEmpty);

      // 2028 is a leap year, Feb 29 shows on Feb 29
      final on2028Feb29 = datesOn([person], DateTime(2028, 2, 29));
      expect(on2028Feb29, hasLength(1));

      // Should NOT show on 2028-02-28
      final on2028Feb28 = datesOn([person], DateTime(2028, 2, 28));
      expect(on2028Feb28, isEmpty);
    });

    test('a date with remindAhead == null still shows', () {
      final person = Person(
        id: '1',
        name: 'Charlie',
        stage: Stage.customer,
        stageSince: DateTime(2020),
        dates: [
          PersonDate(
            id: 'd1',
            kind: DateKind.custom,
            label: 'Anniversary',
            month: 6,
            day: 15,
            remindAhead: null,
            updatedAt: DateTime.now().toIso8601String(),
          ),
        ],
      );

      final result = datesOn([person], DateTime(2027, 6, 15));
      expect(result, hasLength(1));
      expect(result.first.person.id, '1');
      expect(result.first.date.month, 6);
      expect(result.first.date.day, 15);
      expect(result.first.date.remindAhead, null);
    });

    test('none before its year', () {
      final person = Person(
        id: '1',
        name: 'Dana',
        stage: Stage.customer,
        stageSince: DateTime(2020),
        dates: [
          PersonDate(
            id: 'd1',
            kind: DateKind.birthday,
            month: 4,
            day: 2,
            year: 1985,
            remindAhead: 0,
            updatedAt: DateTime.now().toIso8601String(),
          ),
        ],
      );

      expect(datesOn([person], DateTime(1980, 4, 2)), isEmpty);
      expect(datesOn([person], DateTime(1985, 4, 2)), hasLength(1));
      expect(datesOn([person], DateTime(2027, 4, 2)), hasLength(1));
    });

    test('sorted by name', () {
      final people = [
        Person(
          id: '1',
          name: 'Zoe',
          stage: Stage.customer,
          stageSince: DateTime(2020),
          dates: [
            PersonDate(
              id: 'd1',
              kind: DateKind.birthday,
              month: 5,
              day: 10,
              remindAhead: 0,
              updatedAt: DateTime.now().toIso8601String(),
            ),
          ],
        ),
        Person(
          id: '2',
          name: 'Alice',
          stage: Stage.customer,
          stageSince: DateTime(2020),
          dates: [
            PersonDate(
              id: 'd2',
              kind: DateKind.birthday,
              month: 5,
              day: 10,
              remindAhead: 0,
              updatedAt: DateTime.now().toIso8601String(),
            ),
          ],
        ),
        Person(
          id: '3',
          name: 'Mike',
          stage: Stage.customer,
          stageSince: DateTime(2020),
          dates: [
            PersonDate(
              id: 'd3',
              kind: DateKind.birthday,
              month: 5,
              day: 10,
              remindAhead: 0,
              updatedAt: DateTime.now().toIso8601String(),
            ),
          ],
        ),
      ];

      final result = datesOn(people, DateTime(2027, 5, 10));
      expect(result, hasLength(3));
      expect(result[0].person.name, 'Alice');
      expect(result[1].person.name, 'Mike');
      expect(result[2].person.name, 'Zoe');
    });
  });
}
