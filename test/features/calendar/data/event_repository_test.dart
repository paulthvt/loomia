import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/features/calendar/data/event_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('reads a row: instants in UTC, blank text as null', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-08T17:00:00+00:00',
      'ends_at': null,
      'place': '  ',
      'link': 'https://meet.google.com/abc',
      'notes': 'Bring the diffuser',
    });

    expect(event.id, 'e1');
    expect(event.title, 'Workshop');
    expect(event.startsAt, DateTime.utc(2026, 10, 8, 17));
    expect(event.endsAt, isNull);
    expect(event.place, isNull);
    expect(event.link, 'https://meet.google.com/abc');
    expect(event.notes, 'Bring the diffuser');
  });

  test('reads the checklist corrections by step', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-08T17:00:00+00:00',
      'event_step_override': [
        {
          'step_id': 's1',
          'due_on': '2026-10-06',
          'label': 'Text them',
          'skipped': false,
        },
        {'step_id': 's2', 'due_on': null, 'label': null, 'skipped': true},
      ],
    });

    expect(event.stepOverrides, {
      's1': (dueOn: DateTime(2026, 10, 6), label: 'Text them', skipped: false),
      's2': (dueOn: null, label: null, skipped: true),
    });
    expect(
      eventFromRow({
        'id': 'e1',
        'title': 'Workshop',
        'starts_at': '2026-10-08T17:00:00+00:00',
      }).stepOverrides,
      isEmpty,
    );
  });

  test('writes a draft: local times as UTC instants', () {
    final row = draftToEventRow((
      title: 'Workshop',
      startsAt: DateTime(2026, 10, 8, 19),
      endsAt: DateTime(2026, 10, 8, 21),
      place: 'Studio Lumière',
      link: null,
      notes: null,
      eventWorkflowId: null,
    ));

    expect(row, {
      'title': 'Workshop',
      'starts_at': DateTime(2026, 10, 8, 19).toUtc().toIso8601String(),
      'ends_at': DateTime(2026, 10, 8, 21).toUtc().toIso8601String(),
      'place': 'Studio Lumière',
      'link': null,
      'notes': null,
      'event_workflow_id': null,
    });
  });

  test('reads the attendees and when it was marked done', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-08T17:00:00+00:00',
      'ends_at': null,
      'place': null,
      'link': null,
      'notes': null,
      'done_at': '2026-10-09T08:00:00+00:00',
      'event_attendee': [
        {'person_id': 'p1', 'came': true},
        {'person_id': 'p2', 'came': false},
      ],
    });

    expect(event.doneAt, DateTime.utc(2026, 10, 9, 8));
    expect(event.done, isTrue);
    expect(event.attendees, [
      const Attendee(personId: 'p1', came: true),
      const Attendee(personId: 'p2', came: false),
    ]);
    expect(event.cameCount, 1);
  });

  test('reads who is going, the invite and follow-up days', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-20T17:00:00+00:00',
      'event_attendee': [
        {
          'person_id': 'p1',
          'came': false,
          'going': false,
          'invited_on': '2026-10-10',
          'followed_up_on': '2026-10-14',
          'follow_up_later': '2026-10-16',
          'follow_up_on': '2026-10-17',
        },
        {
          'person_id': 'p2',
          'came': false,
          'going': true,
          'invited_on': '2026-10-10',
          'followed_up_on': null,
          'follow_up_on': null,
        },
      ],
    });

    expect(event.attendees, [
      Attendee(
        personId: 'p1',
        going: false,
        invitedOn: DateTime(2026, 10, 10),
        followedUpOn: DateTime(2026, 10, 14),
        followUpLater: DateTime(2026, 10, 16),
        followUpOn: DateTime(2026, 10, 17),
      ),
      Attendee(personId: 'p2', invitedOn: DateTime(2026, 10, 10)),
    ]);
    expect(event.goingCount, 1);
  });

  test('a row without the embed has nobody invited', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-08T17:00:00+00:00',
    });

    expect(event.attendees, isEmpty);
    expect(event.done, isFalse);
  });

  test("reads its type's colour; no type, none (#516)", () {
    Map<String, dynamic> row(Object? type) => {
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-10-08T17:00:00+00:00',
      'event_workflow': type,
    };

    expect(eventFromRow(row({'color': 'sky'})).color, TagColor.sky);
    expect(eventFromRow(row(null)).color, isNull);
    // A palette key a later release adds: the accent, not a failed load.
    expect(eventFromRow(row({'color': 'coral'})).color, isNull);
  });

  test('writes the event workflow, and no stage mapping (#318)', () {
    final row = draftToEventRow((
      title: 'Workshop',
      startsAt: DateTime(2026, 10, 8, 19),
      endsAt: null,
      place: null,
      link: null,
      notes: null,
      eventWorkflowId: 'w1',
    ));

    expect(row['event_workflow_id'], 'w1');
    expect(row.containsKey('prospect_workflow_id'), isFalse);
  });

  test('reads the series an occurrence is in', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Team call',
      'starts_at': '2026-10-13T17:00:00+00:00',
      'event_series': {
        'id': 's1',
        'every_weeks': 2,
        'first_on': '2026-10-13',
        'until_on': '2026-12-15',
      },
    });

    expect(event.series, (
      id: 's1',
      everyWeeks: 2,
      firstOn: DateTime(2026, 10, 13),
      untilOn: DateTime(2026, 12, 15),
    ));
    expect(
      eventFromRow({
        'id': 'e2',
        'title': 'Coffee',
        'starts_at': '2026-10-13T08:00:00+00:00',
        'event_series': null,
      }).series,
      isNull,
    );
  });

  test('writes a series: local day and time, minutes, zone and rule', () {
    final row = seriesToRow(
      (
        title: 'Team call',
        startsAt: DateTime(2026, 10, 13, 19, 5),
        endsAt: DateTime(2026, 10, 13, 20, 35),
        place: null,
        link: 'https://meet.google.com/abc',
        notes: null,
        eventWorkflowId: null,
      ),
      (everyWeeks: 1, untilOn: DateTime(2026, 12, 15)),
      'Europe/Paris',
    );

    expect(row, {
      'title': 'Team call',
      'first_on': '2026-10-13',
      'starts_time': '19:05',
      'minutes': 90,
      'time_zone': 'Europe/Paris',
      'every_weeks': 1,
      'until_on': '2026-12-15',
      'place': null,
      'link': 'https://meet.google.com/abc',
      'notes': null,
      'event_workflow_id': null,
    });
  });

  test('reads report from jsonb array', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-11-09T19:00:00Z',
      'report': [
        {'label': 'A', 'text': 'x'},
        {'label': 'B', 'text': 'y'},
      ],
    });

    expect(event.report, [(label: 'A', text: 'x'), (label: 'B', text: 'y')]);
  });

  test('null report maps to null', () {
    final event = eventFromRow({
      'id': 'e1',
      'title': 'Workshop',
      'starts_at': '2026-11-09T19:00:00Z',
      'report': null,
    });

    expect(event.report, null);
  });

  test('draftToEventRow has no report key', () {
    final draft = (
      title: 'Workshop',
      startsAt: DateTime(2026, 11, 9, 19),
      endsAt: DateTime(2026, 11, 9, 21),
      place: 'Office',
      link: 'https://meet.example.com',
      notes: 'Bring laptop',
      eventWorkflowId: 'wf1',
    );

    final row = draftToEventRow(draft);

    expect(row.containsKey('report'), false);
    expect(row['title'], 'Workshop');
    expect(row['event_workflow_id'], 'wf1');
  });

  group('close (#621)', () {
    Future<void> closeAgainst(String message) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((request) async {
        request.response
          ..statusCode = 400
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'code': 'P0001',
              'message': message,
              'details': null,
              'hint': null,
            }),
          );
        await request.response.close();
      });
      final client = SupabaseClient(
        'http://${server.address.host}:${server.port}',
        'publishable',
      );
      addTearDown(client.dispose);
      await EventRepository(client)
          .close('e1', const [], const [], DateTime(2026, 12, 4));
    }

    test('already done elsewhere is EventDone, not a failure', () async {
      await expectLater(
        closeAgainst('event e1 is already done'),
        throwsA(isA<EventDone>()),
      );
    });

    test('its other refusals stay failures', () async {
      await expectLater(
        closeAgainst('someone listed is not invited to event e1'),
        throwsA(PeopleFailure.unknown),
      );
    });
  });
}
