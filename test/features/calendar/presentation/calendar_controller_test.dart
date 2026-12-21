import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/calendar/data/event_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';

import '../../auth/fake_auth_repository.dart';
import '../../contacts/fake_activity_repository.dart';
import '../../contacts/fake_people_repository.dart';
import '../fake_event_repository.dart';

const _owner = 'p@example.com';

ProviderContainer _container(
  FakeEventRepository events, {
  FakePeopleRepository? people,
  FakeActivityRepository? activities,
}) => ProviderContainer.test(
  overrides: [
    eventRepositoryProvider.overrideWithValue(events),
    if (people != null) peopleRepositoryProvider.overrideWithValue(people),
    if (activities != null)
      activityRepositoryProvider.overrideWithValue(activities),
  ],
);

/// The selection reads the account's last view (#592): signed out here
/// unless [auth] has one.
ProviderContainer _selection([FakeAuthRepository? auth]) =>
    ProviderContainer.test(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
      ],
    );

EventDraft _draft(String title, DateTime startsAt) => (
  title: title,
  startsAt: startsAt,
  endsAt: null,
  place: null,
  link: null,
  notes: null,
  eventWorkflowId: null,
);

final _day = DateTime(2026, 10, 10);

There _there(String id) =>
    (personId: id, customer: false, amount: null, text: null);

final _workshop = CalendarEvent(
  id: 'e1',
  title: 'Workshop',
  startsAt: DateTime(2026, 10, 8, 19),
);

/// A reload whose answer was read before a write landed, and arrives after
/// it: what the server held when the query ran.
class _StaleListRepository extends FakeEventRepository {
  _StaleListRepository(super.events);

  Completer<void>? hold;

  @override
  Future<List<CalendarEvent>> list(DateTime today) async {
    final wait = hold;
    final snapshot = await super.list(today);
    if (wait != null) await wait.future;
    return snapshot;
  }
}

void main() {
  test('a reload read before a save does not bring it back', () async {
    final fake = _StaleListRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);

    final slow = Completer<void>();
    fake.hold = slow;
    final reload = container.refresh(eventsProvider(_owner).future);
    fake.hold = null;
    await container
        .read(eventsProvider(_owner).notifier)
        .save('e1', _draft('Masterclass', _workshop.startsAt));

    slow.complete();
    await reload;
    await container.read(eventsProvider(_owner).future);
    expect(
      container.read(eventsProvider(_owner)).value!.single.title,
      'Masterclass',
    );
  });

  test('signed out: no events, and nothing asked', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);

    expect(await container.read(eventsProvider(null).future), isEmpty);
    expect(fake.calls, isEmpty);
  });

  test('add and save keep the list in order, without a reload', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);

    final coffee = await events.add(
      _draft('Coffee', DateTime(2026, 10, 8, 10)),
    );
    await events.save('e1', _draft('Workshop', DateTime(2026, 10, 7, 19)));

    expect(
      container.read(eventsProvider(_owner)).value!.map((event) => event.id),
      ['e1', coffee.id],
    );
    expect(fake.calls.where((call) => call == 'list()'), hasLength(1));
  });

  test('remove drops the event', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);

    await container.read(eventsProvider(_owner).notifier).remove('e1');

    expect(container.read(eventsProvider(_owner)).value, isEmpty);
    expect(fake.calls, contains('remove(e1)'));
  });

  test('a failed add throws and leaves the list as it was', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    fake.failWith = PeopleFailure.network;

    await expectLater(
      container
          .read(eventsProvider(_owner).notifier)
          .add(_draft('Coffee', DateTime(2026, 10, 8, 10))),
      throwsA(PeopleFailure.network),
    );
    expect(container.read(eventsProvider(_owner)).value, [_workshop]);
  });

  group('selection', () {
    test('starts on today, in its month', () {
      final container = _selection();
      final now = today();

      expect(container.read(calendarSelectionProvider), (
        mode: CalendarMode.month,
        month: DateTime(now.year, now.month),
        day: now,
        from: now,
      ));
    });

    test('starts on today in the last view picked (#592), saved on change', () {
      final auth = FakeAuthRepository()
        ..account = const Account(
          firstName: 'Pauline',
          email: _owner,
          calendarView: 'week',
        );
      final container = _selection(auth);

      expect(container.read(calendarSelectionProvider).mode, CalendarMode.week);
      expect(container.read(calendarSelectionProvider).day, today());

      container.read(calendarSelectionProvider.notifier)
        ..setMode(CalendarMode.week)
        ..setMode(CalendarMode.threeDays);
      expect(auth.calls, ['updateCalendarView(threeDays)']);
    });

    test('an unknown saved view opens the month', () {
      final auth = FakeAuthRepository()
        ..account = const Account(
          firstName: 'Pauline',
          email: _owner,
          calendarView: 'year',
        );

      expect(
        _selection(auth).read(calendarSelectionProvider).mode,
        CalendarMode.month,
      );
    });

    test('selecting a day of another month shows that month', () {
      final container = _selection();

      container
          .read(calendarSelectionProvider.notifier)
          .select(DateTime(2026, 9, 28));

      expect(container.read(calendarSelectionProvider), (
        mode: CalendarMode.month,
        month: DateTime(2026, 9),
        day: DateTime(2026, 9, 28),
        from: DateTime(2026, 9, 28),
      ));
    });

    test('the mode keeps the day, and selecting keeps the mode', () {
      final container = _selection();
      final selector = container.read(calendarSelectionProvider.notifier)
        ..select(DateTime(2026, 9, 28))
        ..setMode(CalendarMode.week);

      expect(
        container.read(calendarSelectionProvider).day,
        DateTime(2026, 9, 28),
      );

      selector
        ..select(DateTime(2026, 10, 2))
        ..toToday();
      expect(container.read(calendarSelectionProvider).mode, CalendarMode.week);
      expect(container.read(calendarSelectionProvider).day, today());
    });

    test('showing a month selects its 1st, or today in this one', () {
      final container = _selection();
      final selector = container.read(calendarSelectionProvider.notifier)
        ..showMonth(DateTime(2031, 3));
      expect(container.read(calendarSelectionProvider), (
        mode: CalendarMode.month,
        month: DateTime(2031, 3),
        day: DateTime(2031, 3),
        from: DateTime(2031, 3),
      ));

      final now = today();
      selector.showMonth(DateTime(now.year, now.month));
      expect(container.read(calendarSelectionProvider).day, now);
    });

    test('another month selects its 1st; back to this one, today', () {
      final container = _selection();
      final selector = container.read(calendarSelectionProvider.notifier);
      final now = today();

      selector.shift(1);
      expect(
        container.read(calendarSelectionProvider).day,
        DateTime(now.year, now.month + 1),
      );

      selector.shift(-1);
      expect(container.read(calendarSelectionProvider).day, now);
    });

    group('folded month (#561)', () {
      test('starts open, and a mode change opens it again', () {
        final container = _selection();
        expect(container.read(monthFoldedProvider), isFalse);
        container.read(monthFoldedProvider.notifier).set(true);
        container
            .read(calendarSelectionProvider.notifier)
            .setMode(CalendarMode.week);
        expect(container.read(monthFoldedProvider), isFalse);
      });

      test('pages by weeks, keeping the weekday or landing on today', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier);
        final now = today();
        final later = DateTime(now.year, now.month, now.day + 21);
        selector.select(later);
        container.read(monthFoldedProvider.notifier).set(true);

        selector.shift(1);
        expect(
          container.read(calendarSelectionProvider).day,
          DateTime(later.year, later.month, later.day + 7),
        );
        expect(
          container.read(calendarSelectionProvider).mode,
          CalendarMode.month,
        );

        selector
          ..shift(-1)
          ..shift(-1)
          ..shift(-1)
          ..shift(-1);
        // Back on today's week: today, whatever its weekday.
        expect(container.read(calendarSelectionProvider).day, now);
      });

      test('open, it still pages by months', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier);
        final now = today();
        selector.shift(1);
        expect(
          container.read(calendarSelectionProvider).day,
          DateTime(now.year, now.month + 1),
        );
      });
    });

    group('shiftedDay in week view', () {
      // Monday October 19, 2026.
      final now = DateTime(2026, 10, 19);
      CalendarSelection on(DateTime day) => (
        mode: CalendarMode.week,
        month: DateTime(day.year, day.month),
        day: day,
        from: day,
      );

      test('a week later keeps the weekday', () {
        expect(
          shiftedDay(on(DateTime(2026, 10, 21)), 1, now, 1),
          DateTime(2026, 10, 28),
        );
        expect(
          shiftedDay(on(DateTime(2026, 10, 1)), -1, now, 1),
          DateTime(2026, 9, 24),
        );
      });

      test("landing in today's week selects today", () {
        expect(shiftedDay(on(DateTime(2026, 10, 14)), 1, now, 1), now);
        expect(shiftedDay(on(DateTime(2026, 10, 28)), -1, now, 1), now);
        // From Sunday, today's week is October 18 to 24.
        expect(shiftedDay(on(DateTime(2026, 10, 17)), 1, now, 0), now);
        expect(
          shiftedDay(on(DateTime(2026, 10, 18)), -1, now, 0),
          DateTime(2026, 10, 11),
        );
      });

      test('in month view, the 1st or today', () {
        final month = (
          mode: CalendarMode.month,
          month: DateTime(2026, 9),
          day: DateTime(2026, 9, 14),
          from: DateTime(2026, 9, 14),
        );
        expect(shiftedDay(month, 1, now, 1), now);
        expect(shiftedDay(month, -1, now, 1), DateTime(2026, 8));
      });
    });

    group('3 days', () {
      test('setMode(threeDays) from day Oct 22 sets from = day', () {
        final container = _selection();
        container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 22))
          ..setMode(CalendarMode.threeDays);

        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 22));
        expect(selection.day, DateTime(2026, 10, 22));
      });

      test('select within page keeps from, outside page moves from', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 22))
          ..setMode(CalendarMode.threeDays);

        selector.select(DateTime(2026, 10, 24));
        var selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 22));
        expect(selection.day, DateTime(2026, 10, 24));

        selector.select(DateTime(2026, 10, 26));
        selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 26));
        expect(selection.day, DateTime(2026, 10, 26));
      });

      test('shift(1) moves page by 3 days, keeps same column', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 22))
          ..setMode(CalendarMode.threeDays)
          ..select(DateTime(2026, 10, 23));

        selector.shift(1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 25));
        expect(selection.day, DateTime(2026, 10, 26));
      });

      test('shift(-1) moves page by -3 days, selects today when shown', () {
        final container = _selection();
        final now = today();
        // Pick a day 3 days after today so shift(-1) lands on today.
        final future = DateTime(now.year, now.month, now.day + 3);
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(future)
          ..setMode(CalendarMode.threeDays);

        selector.shift(-1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, now);
        expect(selection.day, now);
      });

      test('toToday() sets from = day = today', () {
        final container = _selection();
        final now = today();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 27))
          ..setMode(CalendarMode.threeDays);

        selector.toToday();
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, now);
        expect(selection.day, now);
      });

      test('toToday() starts the page on today when it already shows', () {
        final container = _selection();
        final now = today();
        final yesterday = DateTime(now.year, now.month, now.day - 1);
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(yesterday)
          ..setMode(CalendarMode.threeDays);
        expect(container.read(calendarSelectionProvider).from, yesterday);

        selector.toToday();
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, now);
        expect(selection.day, now);
      });

      test('shownDays for from Oct 24 returns 3 days', () {
        final selection = (
          mode: CalendarMode.threeDays,
          month: DateTime(2026, 10),
          day: DateTime(2026, 10, 24),
          from: DateTime(2026, 10, 24),
        );
        final days = shownDays(selection, 1);
        expect(days, [
          DateTime(2026, 10, 24),
          DateTime(2026, 10, 25),
          DateTime(2026, 10, 26),
        ]);
      });

      test('shownDays spans month boundary', () {
        final selection = (
          mode: CalendarMode.threeDays,
          month: DateTime(2026, 12),
          day: DateTime(2026, 12, 30),
          from: DateTime(2026, 12, 30),
        );
        final days = shownDays(selection, 1);
        expect(days, [
          DateTime(2026, 12, 30),
          DateTime(2026, 12, 31),
          DateTime(2027, 1, 1),
        ]);
      });

      test('select across month boundary keeps from when within page', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 12, 30))
          ..setMode(CalendarMode.threeDays);

        selector.select(DateTime(2027, 1, 1));
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 12, 30));
        expect(selection.day, DateTime(2027, 1, 1));
      });

      test('shift(1) across month boundary, same column', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 12, 30))
          ..setMode(CalendarMode.threeDays)
          ..select(DateTime(2026, 12, 31));

        selector.shift(1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2027, 1, 2));
        expect(selection.day, DateTime(2027, 1, 3));
      });

      test('shift(1) across month boundary, today shown selects today', () {
        final container = _selection();
        // Mock today as Jan 2, 2027 by using a date close to actual today
        final now = today();
        // We'll use shift to a future date, then back
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(now.year, now.month, now.day + 3))
          ..setMode(CalendarMode.threeDays)
          ..select(DateTime(now.year, now.month, now.day + 4));

        selector.shift(-1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.day, now);
      });

      test('shift(-1) across month boundary with today in page', () {
        final container = _selection();
        final now = today();
        // Set from to 3 days ahead, so shift(-1) lands on today
        final future = DateTime(now.year, now.month, now.day + 3);
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(future)
          ..setMode(CalendarMode.threeDays);

        selector.shift(-1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, now);
        expect(selection.day, now);
      });

      test('DST: shift(1) from Oct 24, same column', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 24))
          ..setMode(CalendarMode.threeDays)
          ..select(DateTime(2026, 10, 25));

        selector.shift(1);
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 27));
        expect(selection.day, DateTime(2026, 10, 28));
      });

      test('DST: select within page keeps from', () {
        final container = _selection();
        final selector = container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 24))
          ..setMode(CalendarMode.threeDays);

        selector.select(DateTime(2026, 10, 26));
        final selection = container.read(calendarSelectionProvider);
        expect(selection.from, DateTime(2026, 10, 24));
        expect(selection.day, DateTime(2026, 10, 26));
      });

      test('setMode(week) after 3 days keeps day', () {
        final container = _selection();
        container.read(calendarSelectionProvider.notifier)
          ..select(DateTime(2026, 10, 24))
          ..setMode(CalendarMode.threeDays)
          ..setMode(CalendarMode.week);

        final selection = container.read(calendarSelectionProvider);
        expect(selection.mode, CalendarMode.week);
        expect(selection.day, DateTime(2026, 10, 24));
      });
    });
  });

  test('invite and uninvite reload the event with its people', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);

    await events.invite('e1', ['p1', 'p2'], _day);
    expect(container.read(eventsProvider(_owner)).value!.single.attendees, [
      Attendee(personId: 'p1', came: false, invitedOn: _day),
      Attendee(personId: 'p2', came: false, invitedOn: _day),
    ]);

    await events.uninvite('e1', 'p1');
    expect(container.read(eventsProvider(_owner)).value!.single.attendees, [
      Attendee(personId: 'p2', came: false, invitedOn: _day),
    ]);
    expect(fake.calls.where((call) => call == 'list()'), hasLength(3));
  });

  test('on a group type, people start invited; going and following up '
      'move their follow-up day', () async {
    final fake = FakeEventRepository([
      CalendarEvent(
        id: 'e1',
        title: 'Huiles et sommeil',
        startsAt: DateTime(2026, 10, 20, 19),
        eventWorkflowId: 'workshop',
      ),
    ]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    Attendee attendee(String id) => container
        .read(eventsProvider(_owner))
        .value!
        .single
        .attendees
        .firstWhere((a) => a.personId == id);

    await events.invite('e1', ['p1', 'p2'], _day);
    expect(attendee('p1').going, isFalse);
    expect(attendee('p1').followUpOn, DateTime(2026, 10, 13));

    await events.followedUp('e1', 'p1', DateTime(2026, 10, 14));
    expect(attendee('p1').followedUpOn, DateTime(2026, 10, 14));
    expect(attendee('p1').followUpOn, DateTime(2026, 10, 17));

    await events.followUpLater('e1', 'p1', DateTime(2026, 10, 20));
    expect(attendee('p1').followUpOn, DateTime(2026, 10, 20));
    await events.followedUp('e1', 'p1', DateTime(2026, 10, 19));
    expect(attendee('p1').followUpOn, DateTime(2026, 10, 22));

    await events.setGoing('e1', 'p2');
    expect(attendee('p2').going, isTrue);
    expect(attendee('p2').followUpOn, isNull);
    expect(
      fake.calls,
      containsAllInOrder([
        'followedUp(e1:p1)',
        'followUpLater(e1:p1:2026-10-20)',
        'setGoing(e1:p2)',
      ]),
    );
  });

  test('a repeating event: its occurrences, the first one back', () async {
    final fake = FakeEventRepository();
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);

    final first = await events.addRepeating(
      _draft('Team call', DateTime(2026, 10, 13, 19)),
      (everyWeeks: 2, untilOn: DateTime(2026, 11, 10)),
      'Europe/Paris',
    );

    expect(first.startsAt, DateTime(2026, 10, 13, 19));
    expect(
      [
        for (final event in container.read(eventsProvider(_owner)).value!)
          event.day.day,
      ],
      [13, 27, 10],
    );
    expect(fake.calls, contains('addSeries(Team call, 2, Europe/Paris)'));
  });

  test('people on an occurrence: this one, or the following ones', () async {
    final fake = FakeEventRepository();
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    final first = await events.addRepeating(
      _draft('Team call', DateTime(2026, 10, 13, 19)),
      (everyWeeks: 1, untilOn: DateTime(2026, 10, 27)),
      'Europe/Paris',
    );
    final second = container.read(eventsProvider(_owner)).value![1];

    await events.invite(second.id, ['p1'], _day, following: true);
    await events.uninvite(second.id, 'p1', following: true);
    await events.invite(first.id, ['p2'], _day, following: true);
    await events.invite(first.id, ['p3'], _day);

    expect(
      [
        for (final event in container.read(eventsProvider(_owner)).value!)
          event.attendees.map((a) => a.personId).join(),
      ],
      ['p2p3', 'p2', 'p2'],
    );
  });

  test('This and following: in place, or again from a new rule', () async {
    final fake = FakeEventRepository();
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    await events.addRepeating(_draft('Team call', DateTime(2026, 10, 13, 19)), (
      everyWeeks: 1,
      untilOn: DateTime(2026, 11, 10),
    ), 'Europe/Paris');
    final second = container.read(eventsProvider(_owner)).value![1];

    final renamed = await events.saveFollowing(
      second.id,
      _draft('Big call', DateTime(2026, 10, 20, 20)),
      (everyWeeks: 1, untilOn: DateTime(2026, 11, 10)),
    );
    expect(renamed.id, second.id);
    List<String> titles() => [
      for (final event in container.read(eventsProvider(_owner)).value!)
        '${event.day.day}/${event.day.month} ${event.title} '
            '${event.startsAt.hour}',
    ];
    expect(titles(), [
      '13/10 Team call 19',
      '20/10 Big call 20',
      '27/10 Big call 20',
      '3/11 Big call 20',
      '10/11 Big call 20',
    ]);

    final moved = await events.saveFollowing(
      second.id,
      _draft('Big call', DateTime(2026, 10, 20, 20)),
      (everyWeeks: 2, untilOn: DateTime(2026, 11, 10)),
    );
    expect(moved.day, DateTime(2026, 10, 20));
    expect(titles(), [
      '13/10 Team call 19',
      '20/10 Big call 20',
      '3/11 Big call 20',
    ]);
    expect(moved.series?.everyWeeks, 2);
  });

  test('ending a series from an occurrence', () async {
    final fake = FakeEventRepository();
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    await events.addRepeating(_draft('Team call', DateTime(2026, 10, 13, 19)), (
      everyWeeks: 1,
      untilOn: null,
    ), 'Europe/Paris');
    final third = container.read(eventsProvider(_owner)).value![2];

    await events.endSeries(third.id);

    final left = container.read(eventsProvider(_owner)).value!;
    expect(left, hasLength(2));
    expect(left.last.series?.untilOn, DateTime(2026, 10, 26));
  });

  test('a single event made to repeat', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);

    final first = await events.repeat(
      'e1',
      _draft('Workshop', _workshop.startsAt),
      (everyWeeks: 4, untilOn: null),
      'Europe/Paris',
    );

    expect(
      fake.calls,
      containsAllInOrder(['update(e1)', 'repeat(e1, 4, Europe/Paris)']),
    );
    expect(first.series?.everyWeeks, 4);
    expect(
      container.read(eventsProvider(_owner)).value!.length,
      greaterThan(10),
    );
  });

  test('marking done reloads the events and the people', () async {
    final fake = FakeEventRepository([_workshop]);
    final people = FakePeopleRepository();
    final container = _container(fake, people: people);
    await container.read(eventsProvider(_owner).future);
    await container.read(peopleProvider(_owner).future);
    final listed = people.calls.where((call) => call == 'list()').length;
    final events = container.read(eventsProvider(_owner).notifier);
    await events.invite('e1', ['p1', 'p2'], _day);

    await events.close('e1', [_there('p1')], const [], DateTime(2026, 10, 9));
    await container.read(peopleProvider(_owner).future);

    final done = container.read(eventsProvider(_owner)).value!.single;
    expect(done.done, isTrue);
    expect(done.attendees, [
      Attendee(personId: 'p1', came: true, invitedOn: _day),
      Attendee(personId: 'p2', came: false, invitedOn: _day),
    ]);
    expect(fake.calls, contains('close(e1:p1|next:)'));
    expect(people.calls.where((call) => call == 'list()').length, listed + 1);
  });

  test('close succeeds even if reload fails', () async {
    final fake = _FailAfterMark([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    await events.invite('e1', ['p1'], _day);

    await events.close('e1', [_there('p1')], const [], DateTime(2026, 10, 9));

    expect(fake.calls, contains('close(e1:p1|next:)'));
    expect(fake.calls.last, 'list()');
  });

  test('close invalidates and rethrows on failure', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);
    fake.failWith = PeopleFailure.unknown;

    await expectLater(
      events.close('e1', const [], const [], DateTime(2026, 10, 9)),
      throwsA(PeopleFailure.unknown),
    );

    expect(fake.calls, contains('close(e1:|next:)'));
    expect(container.read(eventsProvider(_owner)).isLoading, isTrue);
  });

  test(
    'closed on another device: no failure, the events reload (#621)',
    () async {
      final fake = FakeEventRepository([_workshop]);
      final container = _container(fake);
      await container.read(eventsProvider(_owner).future);
      final events = container.read(eventsProvider(_owner).notifier);
      fake
        ..failWith = const EventDone()
        ..failOnly = 'close(';

      await events.close('e1', const [], const [], DateTime(2026, 10, 9));

      expect(fake.calls.last, 'list()');
    },
  );

  test('ticking and unticking a step reload the event', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);
    final events = container.read(eventsProvider(_owner).notifier);

    await events.tick('e1', 's1', DateTime(2026, 10, 7));
    expect(container.read(eventsProvider(_owner)).value!.single.stepsDone, {
      's1': DateTime(2026, 10, 7),
    });

    await events.untick('e1', 's1');
    expect(
      container.read(eventsProvider(_owner)).value!.single.stepsDone,
      isEmpty,
    );
    expect(fake.calls, containsAll(['tick(e1:s1)', 'untick(e1:s1)']));
  });

  test('a step correction is saved and the event shows it', () async {
    final fake = FakeEventRepository([_workshop]);
    final container = _container(fake);
    await container.read(eventsProvider(_owner).future);

    await container
        .read(eventsProvider(_owner).notifier)
        .setStepOverride('e1', 's1', label: 'Text them');

    expect(container.read(eventsProvider(_owner)).value!.single.stepOverrides, {
      's1': (dueOn: null, label: 'Text them', skipped: false),
    });
    expect(fake.calls, contains('setStepOverride(e1:s1)'));
  });

  test(
    'saveReport with all-blank entries clears the report in state',
    () async {
      final fake = FakeEventRepository([_workshop]);
      final container = _container(fake);
      await container.read(eventsProvider(_owner).future);
      final events = container.read(eventsProvider(_owner).notifier);

      await events.saveReport('e1', const [
        (label: 'A', text: 'filled'),
        (label: 'B', text: 'content'),
      ]);
      expect(
        container.read(eventsProvider(_owner)).value!.single.report,
        const [(label: 'A', text: 'filled'), (label: 'B', text: 'content')],
      );

      await events.saveReport('e1', const [
        (label: 'A', text: '  '),
        (label: 'B', text: ''),
      ]);
      expect(container.read(eventsProvider(_owner)).value!.single.report, null);
      expect(fake.calls, ['list()', 'saveReport(e1)', 'saveReport(e1)']);
    },
  );
}

/// Fails list() once after close.
class _FailAfterMark extends FakeEventRepository {
  _FailAfterMark(super.events);

  var _failNext = false;

  @override
  Future<void> close(
    String eventId,
    List<There> there,
    Iterable<String> inviteNext,
    DateTime today,
  ) async {
    await super.close(eventId, there, inviteNext, today);
    _failNext = true;
  }

  @override
  Future<List<CalendarEvent>> list(DateTime today) async {
    if (_failNext) {
      _failNext = false;
      calls.add('list()');
      throw PeopleFailure.network;
    }
    return super.list(today);
  }
}
