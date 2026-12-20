import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';

typedef DayDate = ({Person person, PersonDate date});

/// Returns every date whose occurrence in [day]'s year equals [day], sorted by
/// searchKey(name).
List<DayDate> datesOn(List<Person> people, DateTime day) {
  final matches = <DayDate>[];

  for (final person in people) {
    for (final date in person.dates) {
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
