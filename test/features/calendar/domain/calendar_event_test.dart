import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';

CalendarEvent _event(String id, DateTime startsAt) =>
    CalendarEvent(id: id, title: id, startsAt: startsAt);

void main() {
  test('an event just after local midnight is on that local day', () {
    // The previous day in UTC east of Greenwich.
    final late = _event('late', DateTime(2026, 10, 8, 0, 30).toUtc());

    expect(late.day, DateTime(2026, 10, 8));
    expect(eventsOn([late], DateTime(2026, 10, 8)), [late]);
    expect(eventsOn([late], DateTime(2026, 10, 7)), isEmpty);
  });

  test("a day's events, earliest first", () {
    final evening = _event('evening', DateTime(2026, 10, 8, 19));
    final lunch = _event('lunch', DateTime(2026, 10, 8, 12));
    final other = _event('other', DateTime(2026, 10, 9, 9));

    expect(eventsOn([evening, other, lunch], DateTime(2026, 10, 8)), [
      lunch,
      evening,
    ]);
    expect(byStart([evening, other, lunch]), [lunch, evening, other]);
  });

  test('events per local day', () {
    expect(
      eventsPerDay([
        _event('a', DateTime(2026, 10, 8, 10)),
        _event('b', DateTime(2026, 10, 8, 19)),
        _event('c', DateTime(2026, 10, 14, 19)),
      ]),
      {DateTime(2026, 10, 8): 2, DateTime(2026, 10, 14): 1},
    );
  });

  group('normaliseLink', () {
    test('adds https to a bare address', () {
      expect(
        normaliseLink(' meet.google.com/abc '),
        'https://meet.google.com/abc',
      );
    });

    test('keeps an http(s) link', () {
      expect(normaliseLink('https://zoom.us/j/1'), 'https://zoom.us/j/1');
      expect(normaliseLink('http://example.com'), 'http://example.com');
    });

    test('refuses what is not a web address', () {
      expect(normaliseLink(''), isNull);
      expect(normaliseLink('   '), isNull);
      expect(normaliseLink('hello'), isNull);
      expect(normaliseLink('ftp://example.com'), isNull);
      expect(normaliseLink('javascript:alert(1)'), isNull);
    });
  });

  test('a link is shown without its scheme', () {
    expect(shownLink('https://meet.google.com/abc'), 'meet.google.com/abc');
    expect(shownLink('http://example.com'), 'example.com');
  });

  test('directions open Apple Maps on iOS, Google Maps elsewhere', () {
    final apple = mapsUri('Studio Lumière, Lyon', apple: true);
    expect(apple.host, 'maps.apple.com');
    expect(apple.queryParameters, {'q': 'Studio Lumière, Lyon'});

    final google = mapsUri('Studio Lumière, Lyon', apple: false);
    expect(google.host, 'www.google.com');
    expect(google.path, '/maps/search/');
    expect(google.queryParameters, {
      'api': '1',
      'query': 'Studio Lumière, Lyon',
    });
  });

  group('canMarkDone', () {
    final starts = DateTime(2026, 10, 8, 19);
    CalendarEvent event({
      List<Attendee> attendees = const [Attendee(personId: 'p1', came: false)],
      DateTime? doneAt,
    }) => CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: starts,
      attendees: attendees,
      doneAt: doneAt,
    );

    test('once it has started, with someone invited', () {
      expect(event().canMarkDone(starts), isTrue);
      expect(event().canMarkDone(DateTime(2026, 10, 9)), isTrue);
    });

    test('not before it starts, not with nobody, not twice', () {
      expect(event().canMarkDone(DateTime(2026, 10, 8, 18, 59)), isFalse);
      expect(event(attendees: const []).canMarkDone(starts), isFalse);
      expect(event(doneAt: starts).canMarkDone(starts), isFalse);
    });
  });

  group('isOver', () {
    final starts = DateTime(2026, 10, 8, 19);
    final ends = DateTime(2026, 10, 8, 21);
    final timed = CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: starts,
      endsAt: ends,
    );
    final open = CalendarEvent(id: 'e2', title: 'Call', startsAt: starts);

    test('once it has ended, not while it runs', () {
      expect(timed.isOver(DateTime(2026, 10, 8, 20)), isFalse);
      expect(timed.isOver(ends), isFalse);
      expect(timed.isOver(DateTime(2026, 10, 8, 21, 1)), isTrue);
    });

    test('with no end, once it has started', () {
      expect(open.isOver(starts), isFalse);
      expect(open.isOver(DateTime(2026, 10, 8, 19, 1)), isTrue);
    });
  });

  group('stepDue', () {
    CalendarEvent on(DateTime startsAt) =>
        CalendarEvent(id: 'e', title: 'Workshop', startsAt: startsAt);
    EventWorkflowStep step(int days) =>
        EventWorkflowStep(id: 's', label: 'Step', days: days);

    test('the event day plus days, before or after', () {
      final event = on(DateTime(2026, 10, 8, 19));
      expect(stepDue(event, step(-1)), DateTime(2026, 10, 7));
      expect(stepDue(event, step(0)), DateTime(2026, 10, 8));
      expect(stepDue(event, step(1)), DateTime(2026, 10, 9));
    });

    test('a correction on this event: its own day, title or skip', () {
      final plain = on(DateTime(2026, 10, 8, 19));
      final corrected = CalendarEvent(
        id: 'e',
        title: 'Workshop',
        startsAt: DateTime(2026, 10, 8, 19),
        stepOverrides: {
          's': (
            dueOn: DateTime(2026, 10, 3),
            label: 'Text them',
            skipped: true,
          ),
        },
      );

      expect(stepDue(corrected, step(-1)), DateTime(2026, 10, 3));
      expect(stepLabel(corrected, step(-1)), 'Text them');
      expect(stepSkipped(corrected, step(-1)), isTrue);
      expect(stepLabel(plain, step(-1)), 'Step');
      expect(stepSkipped(plain, step(-1)), isFalse);
    });

    test('across a month end', () {
      expect(
        stepDue(on(DateTime(2026, 10, 1, 10)), step(-1)),
        DateTime(2026, 9, 30),
      );
      expect(
        stepDue(on(DateTime(2026, 10, 31, 10)), step(1)),
        DateTime(2026, 11),
      );
    });
  });
}
