import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';

/// In-memory sent follow-ups; records calls and fails on demand.
class FakeFollowUpRepository implements FollowUpRepository {
  FakeFollowUpRepository([Iterable<SentFollowUp> sent = const []])
    : store = [...sent];

  final List<SentFollowUp> store;
  final List<String> calls = [];

  /// Thrown by the next send while set: a [SendFailure].
  Object? failWith;

  var _next = 0;

  @override
  Future<void> send({
    required String eventId,
    required String personId,
    required String title,
    required DateTime dueOn,
  }) async {
    calls.add('send($eventId, $personId, $title, ${_day(dueOn)})');
    final failure = failWith;
    if (failure != null) throw failure;
    store.add(
      SentFollowUp(
        id: 'sent-${_next++}',
        eventId: eventId,
        title: title,
        dueOn: dueOn,
        name: 'Sent',
        sentAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<SentFollowUp>> sent(String eventId) async {
    calls.add('sent($eventId)');
    return store.where((s) => s.eventId == eventId).toList();
  }

  @override
  Future<void> remove(String id) async {
    calls.add('remove($id)');
    store.removeWhere((s) => s.id == id);
  }

  String _day(DateTime day) =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}
