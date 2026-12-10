import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The `message_template` table (#628). Every method throws `PeopleFailure`
/// and nothing else. RLS scopes everything to the user. Which step uses one
/// is written through `WorkflowRepository.updateStep`.
class MessageTemplateRepository {
  MessageTemplateRepository(this._client);

  final SupabaseClient _client;

  static const String _table = 'message_template';
  static const String _columns = 'id, name, body';

  /// Unordered: the controller sorts by `searchKey`.
  Future<List<MessageTemplate>> list() => guardPeople(() async {
    final rows = await _client.from(_table).select(_columns);
    return rows.map(templateFromRow).toList();
  });

  Future<MessageTemplate> add(String name, String body) =>
      guardPeople(() async {
        final row = await _client
            .from(_table)
            .insert({'name': name.trim(), 'body': body.trim()})
            .select(_columns)
            .single();
        return templateFromRow(row);
      });

  Future<void> update(MessageTemplate template) => guardPeople(() async {
    await _client
        .from(_table)
        .update({'name': template.name.trim(), 'body': template.body.trim()})
        .eq('id', template.id);
  });

  /// The steps using it keep going, with no template.
  Future<void> delete(String id) => guardPeople(() async {
    await _client.from(_table).delete().eq('id', id);
  });

  /// The starter templates in [lang], linked to the default steps, once per
  /// account, ever. Call after `WorkflowRepository.seed`.
  Future<void> seed(String lang) => guardPeople(() async {
    await _client.rpc<void>('seed_message_templates', params: {'p_lang': lang});
  });
}

MessageTemplate templateFromRow(Map<String, dynamic> row) => MessageTemplate(
  id: row['id'] as String,
  name: row['name'] as String,
  body: row['body'] as String,
);

final messageTemplateRepositoryProvider = Provider<MessageTemplateRepository>(
  (ref) => MessageTemplateRepository(ref.watch(supabaseClientProvider)),
);
