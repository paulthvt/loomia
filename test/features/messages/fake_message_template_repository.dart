import 'dart:async';

import 'package:loomia/features/messages/data/message_template_repository.dart';
import 'package:loomia/features/messages/domain/message_template.dart';

/// An in-memory `message_template` table that records calls, and fails or
/// stalls on demand.
class FakeMessageTemplateRepository implements MessageTemplateRepository {
  FakeMessageTemplateRepository([
    Iterable<MessageTemplate> templates = const [],
  ]) {
    for (final template in templates) {
      store[template.id] = template;
    }
  }

  final Map<String, MessageTemplate> store = {};

  /// One entry per call, e.g. `add(Hello)`.
  final List<String> calls = <String>[];

  /// Thrown by calls started while set. Use a `PeopleFailure`.
  Object? failWith;

  /// Calls started while set wait on it.
  Completer<void>? gate;

  var _next = 0;

  Future<void> _record(String call) async {
    calls.add(call);
    final failure = failWith;
    final wait = gate;
    if (wait != null) await wait.future;
    if (failure != null) throw failure;
  }

  @override
  Future<List<MessageTemplate>> list() async {
    await _record('list');
    return store.values.toList();
  }

  @override
  Future<MessageTemplate> add(String name, String body) async {
    await _record('add(${name.trim()})');
    final template = MessageTemplate(
      id: 'new-${_next++}',
      name: name.trim(),
      body: body.trim(),
    );
    return store[template.id] = template;
  }

  @override
  Future<void> update(MessageTemplate template) async {
    await _record('update(${template.id}, ${template.name})');
    store[template.id] = template;
  }

  @override
  Future<void> delete(String id) async {
    await _record('delete($id)');
    store.remove(id);
  }

  /// The account's starter set is in: [seed] adds nothing.
  bool seeded = false;

  @override
  Future<bool> seed(String lang) async {
    await _record('seed($lang)');
    if (seeded) return false;
    return seeded = true;
  }
}
