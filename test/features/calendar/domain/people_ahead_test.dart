import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/calendar/domain/people_ahead.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/tasks/domain/task.dart';

Person _person(String id, String name) => Person(
  id: id,
  name: name,
  stage: Stage.prospect,
  stageSince: DateTime.utc(2026),
);

/// A task about [personId].
Task _task(String id, String personId, DateTime due) => Task(
  id: id,
  title: 'Text $id',
  note: null,
  dueOn: due,
  doneOn: null,
  createdAt: DateTime.utc(2026),
  personId: personId,
);

void main() {
  final today = DateTime(2026, 10, 6);
  final thursday = DateTime(2026, 10, 8);

  test('people per day: one per person, from today on', () {
    final ahead = PeopleAhead(
      people: [_person('a', 'Anna'), _person('b', 'Bruno')],
      workflows: const [],
      tasks: [
        _task('r1', 'a', thursday),
        _task('r2', 'a', thursday),
        _task('r3', 'b', thursday),
        _task('r4', 'b', DateTime(2026, 10, 5)),
      ],
      today: today,
    );

    expect(ahead.count(thursday), 2);
    expect(ahead.on(thursday).first.length, 2);
    expect(ahead.count(DateTime(2026, 10, 5)), 0);
    expect(ahead.count(DateTime(2026, 10, 9)), 0);
  });

  test('none has nobody', () {
    expect(const PeopleAhead.none().count(thursday), 0);
  });
}
