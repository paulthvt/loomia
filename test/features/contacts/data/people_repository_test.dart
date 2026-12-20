import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:loomia/core/repeat/repeat.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _row([Map<String, dynamic> changes = const {}]) => {
  'id': 'p1',
  'owner_id': 'u1',
  'name': 'Marie Dupont',
  'stage': 'prospect',
  'prospect_status': 'not_now',
  'phone': '06 12 34 56 78',
  'email': null,
  'instagram': '  ',
  'needs': 'Sleep, stress',
  'products': null,
  'profession': 'Nurse',
  'address': null,
  'notes': '',
  'created_at': '2026-03-04T10:00:00+00:00',
  'stage_since': '2026-04-01T08:00:00+00:00',
  'updated_at': '2026-03-05T10:00:00+00:00',
  ...changes,
};

void main() {
  group('personFromRow', () {
    test("reads the tags' ids, none when absent", () {
      final tagged = personFromRow(
        _row({
          'person_tag': [
            {'tag_id': 't1'},
            {'tag_id': 't2'},
          ],
        }),
      );
      expect(tagged.tagIds, {'t1', 't2'});
      expect(personFromRow(_row({'person_tag': <Object>[]})).tagIds, isEmpty);
      expect(personFromRow(_row()).tagIds, isEmpty);
    });

    test('maps person_date rows, sorted by month then day', () {
      final person = personFromRow(
        _row({
          'person_date': [
            {
              'id': 'd2',
              'kind': 'custom',
              'label': 'Anniversary',
              'month': 10,
              'day': 15,
              'year': null,
              'remind_ahead': 7,
              'checked_for': null,
              'later_until': null,
              'updated_at': '2026-12-19T10:00:00+00:00',
            },
            {
              'id': 'd1',
              'kind': 'birthday',
              'label': null,
              'month': 3,
              'day': 25,
              'year': 1990,
              'remind_ahead': null,
              'checked_for': '2026-03-25T00:00:00',
              'later_until': null,
              'updated_at': '2026-12-19T09:00:00+00:00',
            },
          ],
        }),
      );
      expect(person.dates, hasLength(2));
      // Sorted by month/day: March 25 before October 15
      expect(person.dates[0].id, 'd1');
      expect(person.dates[0].kind, DateKind.birthday);
      expect(person.dates[0].label, isNull);
      expect(person.dates[0].month, 3);
      expect(person.dates[0].day, 25);
      expect(person.dates[0].year, 1990);
      expect(person.dates[0].remindAhead, isNull);
      expect(person.dates[0].checkedFor, DateTime(2026, 3, 25));
      expect(person.dates[0].laterUntil, isNull);
      expect(person.dates[0].updatedAt, '2026-12-19T09:00:00+00:00');

      expect(person.dates[1].id, 'd2');
      expect(person.dates[1].kind, DateKind.custom);
      expect(person.dates[1].label, 'Anniversary');
      expect(person.dates[1].month, 10);
      expect(person.dates[1].day, 15);
      expect(person.dates[1].year, isNull);
      expect(person.dates[1].remindAhead, 7);
    });

    test('an unknown date kind skips that date, not the person', () {
      final person = personFromRow(
        _row({
          'person_date': [
            {
              'id': 'd1',
              'kind': 'anniversary',
              'label': 'Wedding',
              'month': 6,
              'day': 15,
              'updated_at': '2026-12-19T10:00:00+00:00',
            },
            {
              'id': 'd2',
              'kind': 'birthday',
              'month': 3,
              'day': 25,
              'updated_at': '2026-12-19T09:00:00+00:00',
            },
          ],
        }),
      );
      expect(person.dates.map((d) => d.id), ['d2']);
    });

    test('person_date absent or empty: dates is empty', () {
      expect(personFromRow(_row({'person_date': <Object>[]})).dates, isEmpty);
      expect(personFromRow(_row()).dates, isEmpty);
    });

    test('reads her name for the step, none when absent', () {
      expect(
        personFromRow(_row({'step_label': 'Call her'})).stepLabel,
        'Call her',
      );
      expect(personFromRow(_row()).stepLabel, isNull);
    });

    test('reads the photo path, blank as none', () {
      expect(personFromRow(_row({'photo_path': 'u1/abc'})).photoPath, 'u1/abc');
      expect(personFromRow(_row({'photo_path': ' '})).photoPath, isNull);
      expect(personFromRow(_row()).photoPath, isNull);
    });

    test('an edit never writes the photo: only setPhoto does', () {
      final person = personFromRow(_row({'photo_path': 'u1/abc'}));

      expect(personToRow(person).containsKey('photo_path'), isFalse);
    });

    test('reads the LRP day as local midnight, absent as none', () {
      expect(
        personFromRow(_row({'loyalty_since': '2026-10-02'})).loyaltySince,
        DateTime(2026, 10, 2),
      );
      expect(personFromRow(_row()).loyaltySince, isNull);
    });

    test('reads the event planned for their step, absent as none', () {
      expect(
        personFromRow(_row({'planned_event_id': 'e1'})).plannedEventId,
        'e1',
      );
      expect(personFromRow(_row()).plannedEventId, isNull);
    });

    test('reads the LRP renewal day and the last one checked', () {
      final person = personFromRow(
        _row({'loyalty_day': 15, 'loyalty_checked_for': '2026-10-15'}),
      );
      expect(person.loyaltyDay, 15);
      expect(person.loyaltyCheckedFor, DateTime(2026, 10, 15));
      expect(personToRow(person).containsKey('loyalty_day'), isFalse);
    });

    test('reads the later days of a renewal and of what is next; an edit '
        'never writes them', () {
      final person = personFromRow(
        _row({
          'loyalty_later_until': '2026-12-14',
          'next_later_until': '2026-12-20',
        }),
      );
      expect(person.loyaltyLaterUntil, DateTime(2026, 12, 14));
      expect(person.nextLaterUntil, DateTime(2026, 12, 20));
      expect(personFromRow(_row()).loyaltyLaterUntil, isNull);
      expect(personToRow(person).containsKey('loyalty_later_until'), isFalse);
      expect(personToRow(person).containsKey('next_later_until'), isFalse);
    });

    test('reads whether to ask what is next, absent as no', () {
      expect(personFromRow(_row({'needs_next': true})).needsNext, isTrue);
      expect(personFromRow(_row()).needsNext, isFalse);
    });

    test('an edit never writes the LRP: only setLoyalty does', () {
      final person = personFromRow(_row({'loyalty_since': '2026-10-02'}));

      expect(personToRow(person).containsKey('loyalty_since'), isFalse);
    });

    test('maps columns to fields', () {
      final person = personFromRow(_row());

      expect(person.id, 'p1');
      expect(person.name, 'Marie Dupont');
      expect(person.stage, Stage.prospect);
      expect(person.prospectStatus, ProspectStatus.notNow);
      expect(person.phone, '06 12 34 56 78');
      expect(person.needs, 'Sleep, stress');
      expect(person.bio, 'Nurse');
      expect(person.stageSince, DateTime.utc(2026, 4, 1, 8));
      expect(person.createdAt, DateTime.utc(2026, 3, 4, 10));
    });

    test("reads a team member's own profile", () {
      final person = personFromRow(
        _row({
          'stage': 'team',
          'prospect_status': null,
          'why': 'More time with my kids',
          'own_goal': 'Pay for the holidays',
          'time_available': '3 evenings a week',
          'would_love_to': 'Host a workshop',
          'strengths': 'Warm, organised',
          'stuck_on': '',
        }),
      );

      expect(person.why, 'More time with my kids');
      expect(person.ownGoal, 'Pay for the holidays');
      expect(person.timeAvailable, '3 evenings a week');
      expect(person.wouldLoveTo, 'Host a workshop');
      expect(person.strengths, 'Warm, organised');
      expect(person.stuckOn, isNull);
    });

    test("reads a team member's rank and volume", () {
      final person = personFromRow(
        _row({
          'stage': 'team',
          'prospect_status': null,
          'current_level': 'Executive',
          'target_level': 'Elite',
          'target_level_by': '2027-03-01',
          'monthly_volume_target': 100,
        }),
      );

      expect(person.currentLevel, 'Executive');
      expect(person.targetLevel, 'Elite');
      expect(person.targetLevelBy, DateTime(2027, 3));
      expect(person.monthlyVolumeTarget, 100.0);
    });

    test('reads no rank and no volume as null', () {
      final person = personFromRow(_row());
      expect(person.currentLevel, isNull);
      expect(person.targetLevel, isNull);
      expect(person.targetLevelBy, isNull);
      expect(person.monthlyVolumeTarget, isNull);
    });

    test('reads blank text as null', () {
      final person = personFromRow(_row());
      expect(person.email, isNull);
      expect(person.instagram, isNull);
      expect(person.notes, isNull);
    });

    test('reads no_reply', () {
      expect(
        personFromRow(_row({'prospect_status': 'no_reply'})).prospectStatus,
        ProspectStatus.noReply,
      );
    });

    test('an unknown stage is a failure, never a default', () {
      expect(
        () => personFromRow(_row({'stage': 'partner'})),
        throwsA(PeopleFailure.unknown),
      );
    });

    test('an unknown status is a failure, never a default', () {
      expect(
        () => personFromRow(_row({'prospect_status': 'maybe'})),
        throwsA(PeopleFailure.unknown),
      );
    });
  });

  test('personToRow writes snake_case values and nulls for blanks, never the '
      'stage', () {
    final row = personToRow(
      Person(
        id: 'p1',
        name: ' Marie Dupont ',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026, 3, 4),
        prospectStatus: ProspectStatus.noReply,
        phone: '',
        notes: 'Met at the market',
        stuckOn: ' ',
        ownGoal: 'Pay for the holidays',
        currentLevel: ' ',
        targetLevel: 'Elite',
        targetLevelBy: DateTime(2027, 3),
        monthlyVolumeTarget: 99.5,
      ),
    );

    expect(row, {
      'name': 'Marie Dupont',
      'prospect_status': 'no_reply',
      'phone': null,
      'email': null,
      'instagram': null,
      'needs': null,
      'products': null,
      'profession': null,
      'address': null,
      'notes': 'Met at the market',
      'why': null,
      'own_goal': 'Pay for the holidays',
      'time_available': null,
      'would_love_to': null,
      'strengths': null,
      'stuck_on': null,
      'current_level': null,
      'target_level': 'Elite',
      'target_level_by': '2027-03-01',
      'monthly_volume_target': 99.5,
    });
  });

  test('personToRow writes no month when there is none', () {
    final row = personToRow(
      Person(
        id: 'p1',
        name: 'Claire',
        stage: Stage.team,
        stageSince: DateTime.utc(2026, 3, 4),
      ),
    );
    expect(row['target_level_by'], isNull);
    expect(row['monthly_volume_target'], isNull);
  });

  test('draftToRow writes the name, stage and channels', () {
    final row = draftToRow((
      name: ' Lucas ',
      stage: Stage.customer,
      phone: null,
      email: 'lucas@example.com',
      instagram: null,
    ));

    expect(row, {
      'name': 'Lucas',
      'stage': 'customer',
      'phone': null,
      'email': 'lucas@example.com',
      'instagram': null,
    });
  });

  group('a reminder\'s repeat (#486)', () {
    final Repeat monthly = (
      every: 2,
      unit: RepeatUnit.month,
      from: DateTime(2027, 1, 31),
      until: DateTime(2027, 12, 31),
      scheduledOn: DateTime(2027, 3, 31),
    );

    test('reads back what it writes', () {
      final row = {
        'id': 'r1',
        'text': 'Call about the order',
        'due_on': '2027-04-02',
        'created_at': '2027-01-10T09:00:00Z',
        ...repeatColumns(monthly),
      };
      expect(row['repeat_unit'], 'month');
      expect(row['scheduled_on'], '2027-03-31');
      expect(repeatFromRow(row), monthly);
    });

    test('no repeat writes nulls and reads null', () {
      final row = {
        'id': 'r1',
        'text': 'Price list',
        'due_on': '2027-04-02',
        'created_at': '2027-01-10T09:00:00Z',
        ...repeatColumns(null),
      };
      expect(row['repeat_every'], isNull);
      expect(row['repeat_until'], isNull);
      expect(repeatFromRow(row), isNull);
    });
  });

  group('peopleFailureFrom', () {
    test('passes a PeopleFailure through', () {
      expect(peopleFailureFrom(PeopleFailure.network), PeopleFailure.network);
    });

    test('a lost connection is network', () {
      expect(
        peopleFailureFrom(const SocketException('offline')),
        PeopleFailure.network,
      );
      expect(
        peopleFailureFrom(TimeoutException('slow')),
        PeopleFailure.network,
      );
      // storage_client wraps a socket error, its type as the status.
      expect(
        peopleFailureFrom(
          const StorageException('offline', statusCode: 'ClientException'),
        ),
        PeopleFailure.network,
      );
    });

    test('a server refusal is unknown', () {
      expect(
        peopleFailureFrom(const StorageException('Payload too large')),
        PeopleFailure.unknown,
      );
      expect(
        peopleFailureFrom(const StorageException('x', statusCode: '413')),
        PeopleFailure.unknown,
      );
      expect(
        peopleFailureFrom(const PostgrestException(message: 'denied')),
        PeopleFailure.unknown,
      );
    });

    test('a malformed row is unknown', () {
      expect(
        peopleFailureFrom(const FormatException('bad timestamp')),
        PeopleFailure.unknown,
      );
    });

    test('a bug is unknown', () {
      expect(peopleFailureFrom(StateError('bad')), PeopleFailure.unknown);
    });
  });

  group('a person\'s place', () {
    Map<String, dynamic> row([Map<String, dynamic> extra = const {}]) => {
      'id': 'p1',
      'name': 'Sarah',
      'stage': 'prospect',
      'stage_since': '2026-09-01T10:00:00Z',
      'created_at': '2026-09-01T10:00:00Z',
      ...extra,
    };

    test('reads the workflow fields, last_tick as a local day', () {
      final person = personFromRow(
        row({
          'workflow_id': 'w1',
          'at_position': 2.5,
          'last_tick': '2026-09-28',
          'paused_at': '2026-09-29T08:00:00Z',
        }),
      );

      expect(person.place?.workflowId, 'w1');
      expect(person.place?.atPosition, 2.5);
      expect(person.place?.lastTick, DateTime(2026, 9, 28));
      expect(person.pausedAt, DateTime.utc(2026, 9, 29, 8));
    });

    test("reads the server's step and day, due_on as a local day", () {
      final person = personFromRow(
        row({
          'workflow_id': 'w1',
          'at_position': 2,
          'last_tick': '2026-09-28',
          'current_step_id': 's2',
          'due_on': '2026-09-29',
        }),
      );

      expect(person.currentStepId, 's2');
      expect(person.dueOn, DateTime(2026, 9, 29));
    });

    test('reads last_contact_on as a local day', () {
      expect(
        personFromRow(row({'last_contact_on': '2026-09-12'})).lastContactOn,
        DateTime(2026, 9, 12),
      );
      expect(personFromRow(row()).lastContactOn, isNull);
    });

    test('nothing due reads as null', () {
      final person = personFromRow(row());

      expect(person.currentStepId, isNull);
      expect(person.dueOn, isNull);
    });

    test('no workflow is no place, and a half-written one too', () {
      expect(personFromRow(row()).place, isNull);
      expect(
        personFromRow(row({'workflow_id': null, 'at_position': 1})).place,
        isNull,
      );
      expect(personFromRow(row()).pausedAt, isNull);
    });

    test('writes a place as three columns, and null as three nulls', () {
      expect(
        placeToRow((
          workflowId: 'w1',
          atPosition: 3,
          lastTick: DateTime(2026, 1, 5),
        )),
        {'workflow_id': 'w1', 'at_position': 3, 'last_tick': '2026-01-05'},
      );
      expect(placeToRow(null), {
        'workflow_id': null,
        'at_position': null,
        'last_tick': null,
      });
    });

    test('withStatus keeps the place and the pause', () {
      final person = personFromRow(
        row({
          'workflow_id': 'w1',
          'at_position': 1,
          'last_tick': '2026-09-28',
          'paused_at': '2026-09-29T08:00:00Z',
        }),
      ).withStatus(ProspectStatus.thinking);

      expect(person.place?.workflowId, 'w1');
      expect(person.pausedAt, isNotNull);
    });
  });

  group('guardPeople logs', () {
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> subscription;

    setUp(() {
      Logger.root.level = Level.ALL;
      records = [];
      subscription = Logger('people').onRecord.listen(records.add);
    });
    tearDown(() => subscription.cancel());

    Future<void> guard(Object error, Object failure) => expectLater(
      guardPeople<void>(() async => throw error),
      throwsA(failure),
    );

    test('a lost connection is info only', () async {
      await guard(const SocketException('offline'), PeopleFailure.network);
      expect(records.map((r) => r.level), [Level.INFO]);
    });

    test('a server refusal is severe, without its details', () async {
      await guard(
        const PostgrestException(
          message: 'duplicate key',
          code: '23505',
          details: 'Key (email)=(a@b.c)',
        ),
        PeopleFailure.unknown,
      );
      final record = records.single;
      expect(record.level, Level.SEVERE);
      expect(record.message, '23505: duplicate key');
      expect((record.error! as PostgrestException).details, isNull);
      expect(record.stackTrace, isNotNull);
    });

    test('a bug is severe, with its stack', () async {
      await guard(TypeError(), PeopleFailure.unknown);
      final record = records.single;
      expect(record.level, Level.SEVERE);
      expect(record.error, isA<TypeError>());
      expect(record.stackTrace, isNotNull);
    });

    test('a PeopleFailure thrown on purpose logs nothing', () async {
      await guard(PeopleFailure.network, PeopleFailure.network);
      expect(records, isEmpty);
    });
  });

  test(
    'a step moved on elsewhere is StepMoved, not a failure (#607)',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((request) async {
        request.response
          ..statusCode = 400
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'code': 'P0002',
              'message': 'step is not the current step',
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

      await expectLater(
        PeopleRepository(client).skipStep('p1', 's1', DateTime(2026, 12, 5)),
        throwsA(isA<StepMoved>()),
      );
    },
  );

  test('a date write is one request, the row it returns (#672)', () async {
    final requests = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      requests.add('${request.method} ${request.uri.path}');
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      if (request.method != 'DELETE') {
        request.response.write(
          jsonEncode({
            'id': 'd1',
            'kind': 'birthday',
            'label': null,
            'month': 3,
            'day': 25,
            'year': null,
            'remind_ahead': 3,
            'checked_for': null,
            'later_until': '2026-03-24',
            'updated_at': '2026-12-19T10:00:00+00:00',
          }),
        );
      }
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'publishable',
    );
    addTearDown(client.dispose);
    final repository = PeopleRepository(client);
    const PersonDateDraft draft = (
      kind: DateKind.birthday,
      label: null,
      month: 3,
      day: 25,
      year: null,
      remindAhead: 3,
    );

    final added = await repository.addDate('p1', draft);
    expect(added.id, 'd1');
    expect(added.remindAhead, 3);
    await repository.updateDate('d1', draft);
    final later = await repository.laterDate('d1', DateTime(2026, 3, 24));
    expect(later.laterUntil, DateTime(2026, 3, 24));
    await repository.deleteDate('d1');

    expect(requests, [
      'POST /rest/v1/person_date',
      'PATCH /rest/v1/person_date',
      'PATCH /rest/v1/person_date',
      'DELETE /rest/v1/person_date',
    ]);
  });
}
