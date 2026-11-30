import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A repository on a local server that answers every request with
/// [status] and [answer].
Future<FollowUpRepository> _answering(int status, Object? answer) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(server.close);
  server.listen((request) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(answer));
    await request.response.close();
  });
  final client = SupabaseClient(
    'http://${server.address.host}:${server.port}',
    'publishable',
  );
  addTearDown(client.dispose);
  return FollowUpRepository(client);
}

Future<void> _send(FollowUpRepository repository) => repository.send(
  eventId: 'e1',
  personId: 'p1',
  title: 'Pick her kit',
  dueOn: DateTime(2026, 12, 5),
);

void main() {
  test('a refusal is refused, whatever the reason', () async {
    final repository = await _answering(400, {
      'code': 'P0001',
      'message': 'cannot_send',
      'details': null,
      'hint': null,
    });

    await expectLater(_send(repository), throwsA(SendFailure.refused));
  });

  test('no server: network', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close();
    final client = SupabaseClient('http://127.0.0.1:$port', 'publishable');
    addTearDown(client.dispose);

    await expectLater(
      _send(FollowUpRepository(client)),
      throwsA(SendFailure.network),
    );
  });

  test('sent rows parse, oldest first', () async {
    final repository = await _answering(200, [
      {
        'id': 's2',
        'event_id': 'e1',
        'title': 'Later',
        'due_on': '2026-12-06',
        'name': 'Marie',
        'sent_at': '2026-11-30T19:00:00Z',
      },
      {
        'id': 's1',
        'event_id': 'e1',
        'title': 'Pick her kit',
        'due_on': '2026-12-05',
        'name': 'Marie',
        'sent_at': '2026-11-30T18:00:00Z',
      },
    ]);

    final sent = await repository.sent('e1');

    expect(sent.map((s) => s.id), ['s1', 's2']);
    expect(sent.first.dueOn, DateTime(2026, 12, 5));
    expect(sent.first.name, 'Marie');
  });
}
