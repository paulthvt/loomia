import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Follow-ups sent to a connected teammate: `send_follow_up` and the
/// sender's `sent_follow_up` record.
class FollowUpRepository {
  FollowUpRepository(this._client);

  final SupabaseClient _client;

  /// Throws [SendFailure] and nothing else.
  Future<void> send({
    required String eventId,
    required String personId,
    required String title,
    required DateTime dueOn,
  }) async {
    try {
      await _client.rpc<void>(
        'send_follow_up',
        params: {
          'p_event_id': eventId,
          'p_person_id': personId,
          'p_title': title.trim(),
          'p_due_on': dayColumn(dueOn),
        },
      );
    } on PostgrestException catch (e) {
      throw e.code == 'P0001' ? SendFailure.refused : SendFailure.network;
    } catch (_) {
      throw SendFailure.network;
    }
  }

  /// Throws `PeopleFailure`.
  Future<List<SentFollowUp>> sent(String eventId) => guardPeople(() async {
    final rows = await _client
        .from('sent_follow_up')
        .select('id, event_id, title, due_on, name, sent_at')
        .eq('event_id', eventId);
    return rows.map(_fromRow).toList()
      ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
  });

  /// Removes the record only. Throws `PeopleFailure`.
  Future<void> remove(String id) => guardPeople(() async {
    await _client.from('sent_follow_up').delete().eq('id', id);
  });
}

SentFollowUp _fromRow(Map<String, dynamic> row) => SentFollowUp(
  id: row['id'] as String,
  eventId: row['event_id'] as String,
  title: row['title'] as String,
  dueOn: DateTime.parse(row['due_on'] as String),
  name: row['name'] as String,
  sentAt: DateTime.parse(row['sent_at'] as String),
);

final followUpRepositoryProvider = Provider<FollowUpRepository>(
  (ref) => FollowUpRepository(ref.watch(supabaseClientProvider)),
);
