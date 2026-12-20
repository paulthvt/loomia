import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';

typedef DayDate = ({Person person, PersonDate date});

/// Returns every date whose occurrence in [day]'s year equals [day], sorted by
/// searchKey(name). None before a date's year: a 1985 birthday is not in 1980.
/// ponytail: scans everyone per call (a grid asks ~126 days per build, so
/// O(cells × dates)); index by month and day if a profile ever shows it.
List<DayDate> datesOn(List<Person> people, DateTime day) {
  final matches = <DayDate>[];

  for (final person in people) {
    for (final date in person.dates) {
      if (date.year case final year? when day.year < year) continue;
      final occurrence = occurrenceIn(date, day.year);
      if (occurrence.year == day.year &&
          occurrence.month == day.month &&
          occurrence.day == day.day) {
        matches.add((person: person, date: date));
      }
    }
  }

  matches.sort(
    (a, b) => searchKey(a.person.name).compareTo(searchKey(b.person.name)),
  );
  return matches;
}
