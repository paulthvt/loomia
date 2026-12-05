import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _row([Map<String, dynamic> changes = const {}]) => {
  'id': 'a1',
  'owner_id': 'u1',
  'person_id': 'p1',
  'kind': 'call',
  'happened_on': '2026-09-20',
  'text': 'Asked about the cream',
  'stage': null,
  'amount': null,
  'created_at': '2026-09-28T12:00:00+00:00',
  ...changes,
};

void main() {
  group('activityFromRow', () {
    test('maps columns to fields, the day as local midnight', () {
      final activity = activityFromRow(_row());

      expect(activity.id, 'a1');
      expect(activity.personId, 'p1');
      expect(activity.kind, ActivityKind.call);
      expect(activity.happenedOn, DateTime(2026, 9, 20));
      expect(activity.text, 'Asked about the cream');
      expect(activity.stage, isNull);
      expect(activity.createdAt, DateTime.utc(2026, 9, 28, 12));
    });

    test('reads a reminder entry, which the user never picks', () {
      final activity = activityFromRow(_row({'kind': 'reminder'}));
      expect(activity.kind, ActivityKind.reminder);
      expect(ActivityKind.reminder.byUser, isFalse);
    });

    test('reads loyalty entries, which have no text', () {
      final start = activityFromRow(
        _row({'kind': 'loyalty_start', 'text': null}),
      );
      final stop = activityFromRow(
        _row({'kind': 'loyalty_stop', 'text': null}),
      );

      expect(start.kind, ActivityKind.loyaltyStart);
      expect(stop.kind, ActivityKind.loyaltyStop);
      expect(start.text, isNull);
      expect(ActivityKind.loyaltyStart.byUser, isFalse);
      expect(ActivityKind.loyaltyStop.byUser, isFalse);
    });

    test('reads a stage entry', () {
      final activity = activityFromRow(
        _row({'kind': 'stage', 'text': null, 'stage': 'team'}),
      );

      expect(activity.kind, ActivityKind.stage);
      expect(activity.stage, Stage.team);
    });

    test('reads an order amount, whole or not', () {
      expect(
        activityFromRow(_row({'kind': 'order', 'amount': 100})).amount,
        100,
      );
      expect(
        activityFromRow(_row({'kind': 'order', 'text': null, 'amount': 99.5}))
            .amount,
        99.5,
      );
    });

    test('an unknown kind is a failure, never a default', () {
      expect(
        () => activityFromRow(_row({'kind': 'visit'})),
        throwsA(PeopleFailure.unknown),
      );
    });

    test('an unknown stage is a failure, never a default', () {
      expect(
        () => activityFromRow(
          _row({'kind': 'stage', 'text': null, 'stage': 'partner'}),
        ),
        throwsA(PeopleFailure.unknown),
      );
    });
  });

  test('activityDraftToRow writes the day as yyyy-MM-dd and trims', () {
    expect(
      activityDraftToRow('p1', (
        kind: ActivityKind.order,
        happenedOn: DateTime(2026, 3, 4),
        text: '  Two creams ',
        amount: null,
      )),
      {
        'person_id': 'p1',
        'kind': 'order',
        'happened_on': '2026-03-04',
        'text': 'Two creams',
        'amount': null,
      },
    );
  });

  test('activityDraftToRow: an amount alone writes no text', () {
    expect(
      activityDraftToRow('p1', (
        kind: ActivityKind.order,
        happenedOn: DateTime(2026, 3, 4),
        text: '   ',
        amount: 100,
      )),
      {
        'person_id': 'p1',
        'kind': 'order',
        'happened_on': '2026-03-04',
        'text': null,
        'amount': 100,
      },
    );
  });

  test('an own order has no person', () {
    final order = activityFromRow(
      _row({'person_id': null, 'kind': 'order', 'text': null, 'amount': 80}),
    );

    expect(order.personId, isNull);
    expect(order.amount, 80);
  });

  test("a month's order carries its person's name, or none", () {
    final theirs = monthOrderFromRow(
      _row({
        'kind': 'order',
        'amount': 100,
        'person': {'name': 'Marie Dupont'},
      }),
    );
    final own = monthOrderFromRow(
      _row({
        'person_id': null,
        'kind': 'order',
        'text': null,
        'amount': 80,
        'person': null,
      }),
    );

    expect(theirs.personName, 'Marie Dupont');
    expect(theirs.order.amount, 100);
    expect(own.personName, isNull);
  });

  test('activityDraftToRow: an own order writes no person', () {
    final row = activityDraftToRow(null, (
      kind: ActivityKind.order,
      happenedOn: DateTime(2026, 9, 19),
      text: '',
      amount: 100,
    ));

    expect(row['person_id'], isNull);
    expect(row['amount'], 100);
  });

  test('activityEditToRow writes the day, the text and the amount only', () {
    expect(
      activityEditToRow((
        kind: ActivityKind.step,
        happenedOn: DateTime(2026, 10, 1),
        text: ' Sent the samples ',
        amount: null,
      )),
      {'happened_on': '2026-10-01', 'text': 'Sent the samples', 'amount': null},
    );
    expect(
      activityEditToRow((
        kind: ActivityKind.order,
        happenedOn: DateTime(2026, 10, 2),
        text: ' ',
        amount: 55,
      )),
      {'happened_on': '2026-10-02', 'text': null, 'amount': 55},
    );
  });

  test('reads event_id and report from event embed', () {
    final activity = activityFromRow(
      _row({
        'event_id': 'e1',
        'event': {
          'report': [
            {'label': 'A', 'text': 'x'},
            {'label': 'B', 'text': 'y'},
          ],
        },
      }),
    );

    expect(activity.eventId, 'e1');
    expect(activity.report, [(label: 'A', text: 'x'), (label: 'B', text: 'y')]);
  });

  test('null event_id and no event embed map to null', () {
    final activity = activityFromRow(_row({'event_id': null, 'event': null}));

    expect(activity.eventId, null);
    expect(activity.report, null);
  });

  test("list asks for the event's report with each entry", () async {
    // A local server stands in for PostgREST: what matters is the query.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final queries = <Map<String, String>>[];
    server.listen((request) {
      queries.add(request.uri.queryParameters);
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<Object>[]))
        ..close();
    });
    final client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'publishable',
    );
    addTearDown(client.dispose);

    await ActivityRepository(client).list('p1');

    expect(queries.single['select'], '*,event(report)');
    expect(queries.single['person_id'], 'eq.p1');
  });

  test('a log with a task goes through log_with_task (#607)', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    String? path;
    Map<String, dynamic>? body;
    server.listen((request) async {
      path = request.uri.path;
      body =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, dynamic>;
      request.response
        ..headers.contentType = ContentType.json
        ..write('null');
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'publishable',
    );
    addTearDown(client.dispose);

    await ActivityRepository(client).addWithTask(
      'p1',
      (
        kind: ActivityKind.call,
        happenedOn: DateTime(2026, 12, 5),
        text: 'Talked about the kit',
        amount: null,
      ),
      ' Call back ',
      DateTime(2026, 12, 12),
    );

    expect(path, endsWith('/rpc/log_with_task'));
    expect(body?['p_task_title'], 'Call back');
    expect(body?['p_task_on'], '2026-12-12');
    expect(body?['p_person'], 'p1');
  });
}
