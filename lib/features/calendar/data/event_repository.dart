import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The `event` table. Every method throws [PeopleFailure] and nothing else,
/// except [close]'s [EventDone].
/// RLS scopes everything to the user, and `owner_id` defaults to them.
class EventRepository {
  EventRepository(this._client);

  final SupabaseClient _client;

  static const String _table = 'event';

  /// Every column, who is invited, and the series an occurrence is in.
  static const String _columns =
      '*, event_attendee(person_id, came, going, invited_on, followed_up_on, '
      'follow_up_later, follow_up_on), event_step_done(step_id, done_on), '
      'event_step_override(step_id, due_on, label, skipped), '
      'event_series(id, every_weeks, first_on, until_on), '
      'event_workflow(color)';

  /// Every event, earliest first, once every series is generated up to a
  /// year after [today] (the device's).
  // ponytail: loads every event; read a month at a time (the starts_at
  // index is there) once someone has years of them.
  Future<List<CalendarEvent>> list(DateTime today) => guardPeople(() async {
    await _client.rpc<void>(
      'extend_event_series',
      params: {'p_today': dayColumn(today)},
    );
    final rows = await _client.from(_table).select(_columns).order('starts_at');
    return rows.map(eventFromRow).toList();
  });

  /// A new series; its occurrences appear on the next [list]. Returns its id.
  Future<String> addSeries(EventDraft draft, RepeatRule rule, String zone) =>
      guardPeople(() async {
        final row = await _client
            .from('event_series')
            .insert(seriesToRow(draft, rule, zone))
            .select('id')
            .single();
        return row['id'] as String;
      });

  /// [add] and [remove] on [eventId]'s series and on every not done
  /// occurrence from it on.
  Future<void> setSeriesPeople(
    String eventId, {
    Iterable<String> add = const [],
    Iterable<String> remove = const [],
  }) => guardPeople(
    () => _client.rpc<Object?>(
      'set_series_attendees',
      params: {
        'p_event': eventId,
        'p_add': add.toList(),
        'p_remove': remove.toList(),
      },
    ),
  );

  /// Makes [eventId], a single event not done, the first occurrence of a
  /// series repeating by [rule] at its local time in [zone] (#299). Its
  /// people become the series'; the next [list] has the following ones.
  Future<void> repeat(String eventId, RepeatRule rule, String zone) =>
      guardPeople(
        () => _client.rpc<Object?>(
          'repeat_event',
          params: {
            'p_event': eventId,
            'p_every_weeks': rule.everyWeeks,
            'p_until': _dayOrNull(rule.untilOn),
            'p_time_zone': zone,
          },
        ),
      );

  /// "This and following events" on Save: [eventId]'s series and its not
  /// done occurrences from it on become [draft] repeating by [rule]. A new
  /// rule or day generates them again, up to a year after [today]. Returns
  /// the id of the event now in [eventId]'s place.
  Future<String> updateSeries(
    String eventId,
    EventDraft draft,
    RepeatRule rule,
    DateTime today,
  ) => guardPeople(() async {
    final row = draftToEventRow(draft);
    return await _client.rpc<String>(
      'update_event_series',
      params: {
        'p_event': eventId,
        'p_title': row['title'],
        'p_starts_at': row['starts_at'],
        'p_ends_at': row['ends_at'],
        'p_place': row['place'],
        'p_link': row['link'],
        'p_notes': row['notes'],
        'p_event_workflow_id': row['event_workflow_id'],
        'p_every_weeks': rule.everyWeeks,
        'p_until': _dayOrNull(rule.untilOn),
        'p_today': dayColumn(today),
      },
    );
  });

  /// "This and following events" on Delete: the series ends the day before
  /// [eventId]; its not done occurrences from there go.
  Future<void> endSeries(String eventId) => guardPeople(
    () =>
        _client.rpc<Object?>('end_event_series', params: {'p_event': eventId}),
  );

  Future<CalendarEvent> add(EventDraft draft) => guardPeople(() async {
    final row = await _client
        .from(_table)
        .insert(draftToEventRow(draft))
        .select(_columns)
        .single();
    return eventFromRow(row);
  });

  Future<CalendarEvent> update(String id, EventDraft draft) =>
      guardPeople(() async {
        final row = await _client
            .from(_table)
            .update(draftToEventRow(draft))
            .eq('id', id)
            .select(_columns)
            .single();
        return eventFromRow(row);
      });

  Future<void> remove(String id) =>
      guardPeople(() => _client.from(_table).delete().eq('id', id));

  /// Invited on [on], the device's day. Going or not is the server's: not
  /// yet on a group event, going anywhere else.
  Future<void> invite(
    String eventId,
    Iterable<String> personIds,
    DateTime on,
  ) => guardPeople(
    () => _client.from('event_attendee').insert([
      for (final personId in personIds)
        {
          'event_id': eventId,
          'person_id': personId,
          'invited_on': dayColumn(on),
        },
    ]),
  );

  Future<void> setGoing(String eventId, String personId) => guardPeople(
    () => _client
        .from('event_attendee')
        .update({'going': true})
        .eq('event_id', eventId)
        .eq('person_id', personId),
  );

  /// Their next follow-up counts from [on].
  Future<void> followedUp(String eventId, String personId, DateTime on) =>
      guardPeople(
        () => _client
            .from('event_attendee')
            .update({'followed_up_on': dayColumn(on)})
            .eq('event_id', eventId)
            .eq('person_id', personId),
      );

  /// Later from Today (#607): not followed up before [day].
  Future<void> followUpLater(String eventId, String personId, DateTime day) =>
      guardPeople(
        () => _client
            .from('event_attendee')
            .update({'follow_up_later': dayColumn(day)})
            .eq('event_id', eventId)
            .eq('person_id', personId),
      );

  Future<void> uninvite(String eventId, String personId) => guardPeople(
    () => _client
        .from('event_attendee')
        .delete()
        .eq('event_id', eventId)
        .eq('person_id', personId),
  );

  /// Marks it done (#318), in one transaction: who was there, an Event entry
  /// in each of their histories on [today], past their event step of its
  /// type, a prospect who became a customer, the orders; [inviteNext], who
  /// missed it, invited to the next one of its type. Someone not invited is
  /// refused; an event already done throws [EventDone].
  Future<void> close(
    String eventId,
    List<There> there,
    Iterable<String> inviteNext,
    DateTime today,
  ) => guardPeople(() async {
    try {
      await _client.rpc<Object?>(
        'close_event',
        params: {
          'p_event': eventId,
          'p_there': [
            for (final person in there)
              {
                'person': person.personId,
                'customer': person.customer,
                'amount': person.amount,
                'text': person.text,
              },
          ],
          'p_invite_next': inviteNext.toList(),
          'p_today': dayColumn(today),
        },
      );
    } on PostgrestException catch (e) {
      // close_event's other P0001 refusals are bugs; only this one is the
      // event having been closed elsewhere.
      if (e.code == 'P0001' && e.message.endsWith('is already done')) {
        throw const EventDone();
      }
      rethrow;
    }
  });

  /// Ticking a step already ticked (a double tap) keeps the first day.
  Future<void> tick(String eventId, String stepId, DateTime on) => guardPeople(
    () => _client
        .from('event_step_done')
        .upsert(
          {'event_id': eventId, 'step_id': stepId, 'done_on': dayColumn(on)},
          onConflict: 'event_id,step_id',
          ignoreDuplicates: true,
        ),
  );

  /// [stepId]'s own day, title or skip on [eventId] (#607); null keeps the
  /// step's.
  Future<void> setStepOverride(
    String eventId,
    String stepId, {
    DateTime? dueOn,
    String? label,
    bool skipped = false,
  }) => guardPeople(
    () => _client.from('event_step_override').upsert({
      'event_id': eventId,
      'step_id': stepId,
      'due_on': dueOn == null ? null : dayColumn(dueOn),
      'label': _text(label),
      'skipped': skipped,
    }, onConflict: 'event_id,step_id'),
  );

  Future<void> untick(String eventId, String stepId) => guardPeople(
    () => _client
        .from('event_step_done')
        .delete()
        .eq('event_id', eventId)
        .eq('step_id', stepId),
  );

  Future<void> saveReport(String eventId, List<ReportEntry>? report) =>
      guardPeople(() async {
        await _client
            .from(_table)
            .update({
              'report': report == null
                  ? null
                  : [
                      for (final entry in report)
                        {'label': entry.label, 'text': entry.text},
                    ],
            })
            .eq('id', eventId);
      });

  /// The newest done event with a report for [personId] and [eventWorkflowId]
  /// before [before].
  Future<CalendarEvent?> previousReport({
    required String eventWorkflowId,
    required String personId,
    required DateTime before,
  }) => guardPeople(() async {
    final rows = await _client
        .from(_table)
        .select('$_columns, who:event_attendee!inner(person_id)')
        .eq('who.person_id', personId)
        .eq('event_workflow_id', eventWorkflowId)
        .not('done_at', 'is', null)
        .not('report', 'is', null)
        .lt('starts_at', before.toUtc().toIso8601String())
        .order('starts_at', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : eventFromRow(rows.first);
  });
}

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => EventRepository(ref.watch(supabaseClientProvider)),
);

String? _text(Object? value) {
  final text = (value as String?)?.trim();
  return text == null || text.isEmpty ? null : text;
}

String? _dayOrNull(DateTime? day) => day == null ? null : dayColumn(day);

/// A `date` column as local midnight.
DateTime? _day(Object? value) => switch (value) {
  final String day => DateTime.parse(day),
  _ => null,
};

CalendarEvent eventFromRow(Map<String, dynamic> row) => CalendarEvent(
  id: row['id'] as String,
  title: row['title'] as String,
  startsAt: DateTime.parse(row['starts_at'] as String),
  endsAt: switch (row['ends_at']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
  place: _text(row['place']),
  link: _text(row['link']),
  notes: _text(row['notes']),
  doneAt: switch (row['done_at']) {
    final String at => DateTime.parse(at),
    _ => null,
  },
  attendees: [
    for (final attendee
        in ((row['event_attendee'] as List?) ?? const [])
            .cast<Map<String, dynamic>>())
      Attendee(
        personId: attendee['person_id'] as String,
        came: attendee['came'] as bool,
        going: attendee['going'] as bool? ?? true,
        invitedOn: _day(attendee['invited_on']),
        followedUpOn: _day(attendee['followed_up_on']),
        followUpLater: _day(attendee['follow_up_later']),
        followUpOn: _day(attendee['follow_up_on']),
      ),
  ],
  eventWorkflowId: row['event_workflow_id'] as String?,
  color: switch (row['event_workflow']) {
    {'color': final String name} => TagColor.values.asNameMap()[name],
    _ => null,
  },
  stepsDone: {
    for (final done in (row['event_step_done'] as List?) ?? const [])
      (done as Map<String, dynamic>)['step_id'] as String: DateTime.parse(
        done['done_on'] as String,
      ),
  },
  stepOverrides: {
    for (final o
        in ((row['event_step_override'] as List?) ?? const [])
            .cast<Map<String, dynamic>>())
      o['step_id'] as String: (
        dueOn: _day(o['due_on']),
        label: o['label'] as String?,
        skipped: o['skipped'] as bool? ?? false,
      ),
  },
  series: switch (row['event_series']) {
    final Map<String, dynamic> series => (
      id: series['id'] as String,
      everyWeeks: series['every_weeks'] as int,
      firstOn: DateTime.parse(series['first_on'] as String),
      untilOn: switch (series['until_on']) {
        final String day => DateTime.parse(day),
        _ => null,
      },
    ),
    _ => null,
  },
  report: switch (row['report']) {
    final List<dynamic> report => [
      for (final entry in report.cast<Map<String, dynamic>>())
        (label: entry['label'] as String, text: entry['text'] as String),
    ],
    _ => null,
  },
);

/// The series row for New event with Repeat: the first day and the start
/// as a local day and wall-clock time in [zone], so Postgres can place
/// every later start in that zone.
Map<String, Object?> seriesToRow(
  EventDraft draft,
  RepeatRule rule,
  String zone,
) {
  final start = draft.startsAt;
  String two(int value) => value.toString().padLeft(2, '0');
  return {
    'title': draft.title,
    'first_on': dayColumn(start),
    'starts_time': '${two(start.hour)}:${two(start.minute)}',
    'minutes': draft.endsAt?.difference(start).inMinutes,
    'time_zone': zone,
    'every_weeks': rule.everyWeeks,
    'until_on': _dayOrNull(rule.untilOn),
    'place': draft.place,
    'link': draft.link,
    'notes': draft.notes,
    'event_workflow_id': draft.eventWorkflowId,
  };
}

Map<String, Object?> draftToEventRow(EventDraft draft) => {
  'title': draft.title,
  'starts_at': draft.startsAt.toUtc().toIso8601String(),
  'ends_at': draft.endsAt?.toUtc().toIso8601String(),
  'place': draft.place,
  'link': draft.link,
  'notes': draft.notes,
  'event_workflow_id': draft.eventWorkflowId,
};
