import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/today/domain/today_events.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';

final _workshop = EventWorkflow(
  id: 'workshop',
  name: 'Workshop',
  steps: const [
    EventWorkflowStep(id: 'remind', label: 'Remind', days: -1),
    EventWorkflowStep(id: 'thank', label: 'Thank', days: 1),
  ],
);

const _invited = [Attendee(personId: 'p1', came: false)];

CalendarEvent _event(
  String id,
  DateTime startsAt, {
  DateTime? endsAt,
  String? link,
  DateTime? doneAt,
  Map<String, DateTime> stepsDone = const {},
  List<Attendee> attendees = _invited,
  String? eventWorkflowId = 'workshop',
  Map<String, StepOverride> stepOverrides = const {},
}) => CalendarEvent(
  id: id,
  title: id,
  startsAt: startsAt,
  endsAt: endsAt,
  link: link,
  doneAt: doneAt,
  stepsDone: stepsDone,
  attendees: attendees,
  eventWorkflowId: eventWorkflowId,
  stepOverrides: stepOverrides,
);

final _morning = DateTime(2026, 10, 8, 9);

void main() {
  test("today's events, earliest first; tomorrow's wait", () {
    final evening = _event('evening', DateTime(2026, 10, 8, 19));
    final lunch = _event('lunch', DateTime(2026, 10, 8, 12));
    final tomorrow = _event('tomorrow', DateTime(2026, 10, 9, 19));

    final shown = todayEvents([evening, tomorrow, lunch], const [], _morning);

    expect(shown.today, [lunch, evening]);
  });

  test('an event that started and is not done is to mark, once', () {
    final started = _event('started', DateTime(2026, 10, 8, 8));
    final yesterday = _event('yesterday', DateTime(2026, 10, 7, 19));
    final done = _event(
      'done',
      DateTime(2026, 10, 7, 10),
      doneAt: DateTime(2026, 10, 7, 12),
    );
    final nobody = _event(
      'nobody',
      DateTime(2026, 10, 7, 9),
      attendees: const [],
    );
    final old = _event('old', DateTime(2026, 9, 23, 19));

    final shown = todayEvents(
      [started, yesterday, done, nobody, old],
      const [],
      _morning,
    );

    expect(shown.toMark, [yesterday, started]);
    expect(shown.today, isEmpty);
  });

  test('a plain event is not asked about', () {
    final plain = _event(
      'plain',
      DateTime(2026, 10, 7, 19),
      eventWorkflowId: null,
    );
    final mapped = _event('mapped', DateTime(2026, 10, 7, 20));
    final morning = _event(
      'morning',
      DateTime(2026, 10, 8, 8),
      eventWorkflowId: null,
    );

    final shown = todayEvents([plain, mapped, morning], const [], _morning);

    expect(shown.toMark, [mapped]);
    expect(shown.today, [morning]);
  });

  test('a series asks about its latest occurrence only', () {
    CalendarEvent call(String id, DateTime startsAt) => CalendarEvent(
      id: id,
      title: id,
      startsAt: startsAt,
      attendees: _invited,
      eventWorkflowId: 'workshop',
      series: (
        id: 's1',
        everyWeeks: 1,
        firstOn: DateTime(2026, 9, 24),
        untilOn: null,
      ),
    );
    final weeks = [
      call('sep24', DateTime(2026, 9, 24, 19)),
      call('oct1', DateTime(2026, 10, 1, 19)),
      call('oct7', DateTime(2026, 10, 7, 19)),
    ];
    final single = _event('single', DateTime(2026, 10, 6, 19));

    final shown = todayEvents([...weeks, single], const [], _morning);

    expect(shown.toMark, [single, weeks.last]);
  });

  test('steps due today or late, not ticked, within two weeks', () {
    // Due Oct 8 (remind for the 9th) and Oct 7 (thank for the 6th, whose
    // reminder was ticked).
    final friday = _event('friday', DateTime(2026, 10, 9, 19));
    final tuesday = _event(
      'tuesday',
      DateTime(2026, 10, 6, 19),
      doneAt: DateTime(2026, 10, 6, 21),
      stepsDone: {'remind': DateTime(2026, 10, 5)},
    );
    // Thank due Oct 9: tomorrow, not yet. Remind, due Oct 7, is past use on
    // the day itself.
    final today = _event('today', DateTime(2026, 10, 8, 19));
    // Both ticked.
    final ticked = _event(
      'ticked',
      DateTime(2026, 10, 7, 19),
      doneAt: DateTime(2026, 10, 7, 21),
      stepsDone: {
        'remind': DateTime(2026, 10, 6),
        'thank': DateTime(2026, 10, 8),
      },
    );
    // Thank due Sep 21: too old.
    final old = _event('old', DateTime(2026, 9, 20, 19));
    // No checklist.
    final plain = _event(
      'plain',
      DateTime(2026, 10, 7, 19),
      eventWorkflowId: null,
    );

    final steps = todayEvents(
      [friday, tuesday, today, ticked, old, plain],
      [_workshop],
      _morning,
    ).steps;

    expect(
      [
        for (final due in steps)
          '${due.event.id}:${due.step.id}:${due.due.day}',
      ],
      ['tuesday:thank:7', 'friday:remind:8'],
    );
  });

  test(
    'a late prep step shows until the event day, then only on the event',
    () {
      final prep = EventWorkflow(
        id: 'workshop',
        name: 'Workshop',
        steps: const [
          EventWorkflowStep(id: 'order', label: 'Order', days: -3),
          EventWorkflowStep(id: 'setup', label: 'Set up', days: 0),
        ],
      );
      final saturday = _event('saturday', DateTime(2026, 10, 10, 19));
      List<String> due(DateTime now) => [
        for (final step in todayEvents([saturday], [prep], now).steps)
          step.step.id,
      ];

      // Order was due Oct 7: late, still worth doing.
      expect(due(_morning), ['order']);
      // On the day: setting up is due, ordering is past use.
      expect(due(DateTime(2026, 10, 10, 9)), ['setup']);
    },
  );

  test('a step skipped on one event stays on another of its type', () {
    final skipped = _event(
      'skipped',
      DateTime(2026, 10, 7, 19),
      stepOverrides: {'thank': (dueOn: null, label: null, skipped: true)},
    );
    final other = _event('other', DateTime(2026, 10, 7, 12));

    final steps = todayEvents([skipped, other], [_workshop], _morning).steps;

    expect(
      [for (final due in steps) (due.event.id, due.step.id)],
      [('other', 'thank')],
    );
  });

  test('Join from 15 minutes before until the end', () {
    final online = _event(
      'online',
      DateTime(2026, 10, 8, 19),
      endsAt: DateTime(2026, 10, 8, 20),
      link: 'https://meet.google.com/abc',
    );

    expect(canJoin(online, DateTime(2026, 10, 8, 18, 44)), isFalse);
    expect(canJoin(online, DateTime(2026, 10, 8, 18, 45)), isTrue);
    expect(canJoin(online, DateTime(2026, 10, 8, 19, 59)), isTrue);
    expect(canJoin(online, DateTime(2026, 10, 8, 20)), isFalse);
  });

  test('without an end, Join lasts two hours; without a link, never', () {
    final open = _event(
      'open',
      DateTime(2026, 10, 8, 19),
      link: 'https://x.io',
    );
    final inPerson = _event('inPerson', DateTime(2026, 10, 8, 19));

    expect(canJoin(open, DateTime(2026, 10, 8, 20, 59)), isTrue);
    expect(canJoin(open, DateTime(2026, 10, 8, 21)), isFalse);
    expect(canJoin(inPerson, DateTime(2026, 10, 8, 19)), isFalse);
  });

  test('an online event stays in today during Join, moves to toMark after', () {
    final online = _event(
      'online',
      DateTime(2026, 10, 8, 19),
      endsAt: DateTime(2026, 10, 8, 20, 30),
      link: 'https://meet.google.com/abc',
    );
    final inPerson = _event('inPerson', DateTime(2026, 10, 8, 19));

    // At 19:05, online is in today (Join window), inPerson is to mark.
    final duringJoin = todayEvents(
      [online, inPerson],
      const [],
      DateTime(2026, 10, 8, 19, 5),
    );
    expect(duringJoin.today, [online]);
    expect(duringJoin.toMark, [inPerson]);

    // At 20:30, both are to mark.
    final afterJoin = todayEvents(
      [online, inPerson],
      const [],
      DateTime(2026, 10, 8, 20, 30),
    );
    expect(afterJoin.today, isEmpty);
    expect(afterJoin.toMark, [online, inPerson]);
  });
}
