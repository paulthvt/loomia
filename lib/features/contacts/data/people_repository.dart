import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:loomia/core/photos/photo_repository.dart';
import 'package:loomia/core/repeat/repeat.dart';
import 'package:loomia/core/supabase/supabase_provider.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The `person` table. Every method throws [PeopleFailure] and nothing else, so
/// screens never see a `supabase_flutter` type.
///
/// RLS scopes every query to the signed-in user, and `owner_id` defaults to
/// them on insert, so no call here names an owner.
class PeopleRepository {
  PeopleRepository(this._client);

  final SupabaseClient _client;

  static const String _table = 'person';

  /// Every column, the server's computed step, due day and last contact, and
  /// the tags' ids.
  static const String _columns =
      '*, current_step_id, due_on, planned_event_id, needs_next, '
      'last_contact_on, person_tag(tag_id), '
      'person_date(id, kind, label, month, day, year, remind_ahead, checked_for, later_until, updated_at)';

  /// Unordered: the controller sorts by `searchKey`, which Postgres collation
  /// does not match.
  Future<List<Person>> list() => guardPeople(() async {
    final rows = await _client.from(_table).select(_columns);
    return rows.map(personFromRow).toList();
  });

  Future<Person> add(PersonDraft draft, {WorkflowPlace? place}) =>
      guardPeople(() async {
        final row = await _client
            .from(_table)
            .insert({...draftToRow(draft), ...placeToRow(place)})
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// One insert for the whole batch: all of them are saved, or none. Each
  /// starts at [place], in their stage since [stageSince]; null is now.
  Future<List<Person>> addAll(
    List<PersonDraft> drafts, {
    WorkflowPlace? place,
    DateTime? stageSince,
  }) => guardPeople(() async {
    final rows = await _client
        .from(_table)
        .insert([
          for (final draft in drafts)
            {
              ...draftToRow(draft),
              ...placeToRow(place),
              if (stageSince != null)
                'stage_since': stageSince.toUtc().toIso8601String(),
            },
        ])
        .select(_columns);
    return rows.map(personFromRow).toList();
  });

  /// [stageSince] corrects the day the stage began (#179); null keeps it, so
  /// a stale copy never moves it back.
  Future<Person> update(Person person, {DateTime? stageSince}) =>
      _write(person.id, {
        ...personToRow(person),
        if (stageSince != null)
          'stage_since': stageSince.toUtc().toIso8601String(),
      });

  /// One request: all of them are deleted, or none.
  Future<void> delete(List<String> ids) =>
      guardPeople(() => _client.from(_table).delete().inFilter('id', ids));

  /// Writes the stage and the workflow that follows it, in one update for all
  /// of [ids]; a null [place] is "nothing for now". The database sets
  /// [Person.stageSince], clears a leaving prospect's status and any pause,
  /// and records each change in the history; the returned people are the
  /// rows as it left them.
  Future<List<Person>> setStage(
    List<String> ids,
    Stage stage, {
    WorkflowPlace? place,
  }) => _writeAll(ids, {'stage': stage.name, ...placeToRow(place)});

  /// Change workflow, for all of [ids] in one update. Picking what comes next
  /// also ends a pause.
  Future<List<Person>> setPlace(List<String> ids, WorkflowPlace? place) =>
      _writeAll(ids, {...placeToRow(place), 'paused_at': null});

  /// Adds [add] to and removes [remove] from all of [ids], in one
  /// transaction (#332); returns the rows as it left them.
  Future<List<Person>> setTags(
    List<String> ids,
    Set<String> add,
    Set<String> remove,
  ) => guardPeople(() async {
    await _client.rpc<void>(
      'set_person_tags',
      params: {
        'p_people': ids,
        'p_add': add.toList(),
        'p_remove': remove.toList(),
      },
    );
    final rows = await _client
        .from(_table)
        .select(_columns)
        .inFilter('id', ids);
    return rows.map(personFromRow).toList();
  });

  /// Null: no photo. The file itself is the caller's (`swapPhoto`).
  Future<Person> setPhoto(String id, String? path) =>
      _write(id, {'photo_path': path});

  /// [notNow] also sets a prospect's status to Not now.
  /// Corrects the day their stage began. The database moves the latest stage
  /// entry in the history with it.
  Future<Person> setStageSince(String id, DateTime at) =>
      _write(id, {'stage_since': at.toUtc().toIso8601String()});

  Future<Person> pause(String id, DateTime at, {required bool notNow}) =>
      _write(id, {
        'paused_at': at.toUtc().toIso8601String(),
        if (notNow) 'prospect_status': _statusColumn[ProspectStatus.notNow],
      });

  /// The same step comes back, due counted from [today].
  Future<Person> resume(String id, DateTime today) =>
      _write(id, {'paused_at': null, 'last_tick': dayColumn(today)});

  /// Ticks [stepId], which must be the person's current step: the history
  /// entry and the move, in one transaction on the server, which also finds
  /// the next step. Any other step (a stale tick) is refused.
  Future<Person> completeStep(String personId, String stepId, DateTime on) =>
      guardPeople(() async {
        final row = await _client
            .rpc<Object?>(
              'complete_step',
              params: {
                'p_person': personId,
                'p_step': stepId,
                'p_on': dayColumn(on),
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// Her own name for her current step (#607); blank or null takes it back.
  Future<Person> renameStep(String personId, String? label) =>
      _write(personId, {'step_label': _text(label)});

  /// Moves past [stepId], her current step, with no history entry; the next
  /// one counts from [today]. Any other step is refused.
  Future<Person> skipStep(String personId, String stepId, DateTime today) =>
      _onCurrentStep(() async {
        final row = await _client
            .rpc<Object?>(
              'skip_step',
              params: {
                'p_person': personId,
                'p_step': stepId,
                'p_today': dayColumn(today),
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// Puts off [stepId], the person's current step, to [until] (#315, #607).
  /// The server refuses another step.
  Future<Person> postponeStep(String personId, String stepId, DateTime until) =>
      _onCurrentStep(() async {
        final row = await _client
            .rpc<Object?>(
              'postpone_step',
              params: {
                'p_person': personId,
                'p_step': stepId,
                'p_until': dayColumn(until),
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// Not now on Catch up for all of [ids] on [day]; null takes it back
  /// (#481).
  Future<List<Person>> dismissCatchUp(List<String> ids, DateTime? day) =>
      _writeAll(ids, {
        'catch_up_dismissed_on': day == null ? null : dayColumn(day),
      });

  /// Later from Today (#607): the renewal ([loyalty]) or what comes next
  /// ([next]) asked again on that day. Writes only what is passed.
  Future<Person> setLater(String id, {DateTime? loyalty, DateTime? next}) =>
      _write(id, {
        if (loyalty != null) 'loyalty_later_until': dayColumn(loyalty),
        if (next != null) 'next_later_until': dayColumn(next),
      });

  /// Their LRP renews on [day] of the month, 1 to 28 (#317).
  Future<Person> setLoyaltyDay(String id, int day) =>
      _write(id, {'loyalty_day': day});

  /// Checked in about the LRP renewal on [renewal], on [on]: a reminder
  /// entry with [text], in one transaction. The same renewal again adds
  /// nothing.
  Future<Person> checkLoyalty(
    String personId,
    DateTime renewal,
    DateTime on,
    String text,
  ) => guardPeople(() async {
    final row = await _client
        .rpc<Object?>(
          'check_loyalty',
          params: {
            'p_person': personId,
            'p_renewal': dayColumn(renewal),
            'p_on': dayColumn(on),
            'p_text': text,
          },
        )
        .select(_columns)
        .single();
    return personFromRow(row);
  });

  /// Starts their LRP on [since], moves it there, or stops it ([since] null,
  /// dated [today]). The server writes the history entry in the same
  /// transaction.
  Future<Person> setLoyalty(String personId, DateTime? since, DateTime today) =>
      guardPeople(() async {
        final row = await _client
            .rpc<Object?>(
              'set_loyalty',
              params: {
                'p_person': personId,
                'p_since': since == null ? null : dayColumn(since),
                'p_today': dayColumn(today),
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// Takes back the tick of [stepId] on [on] (#372): the step, its due day
  /// ([lastTick], as before the tick), the entry, and an LRP the tick
  /// started. [updatedAt] is the person's as the tick returned it; any
  /// change since is refused with [UndoStale].
  Future<Person> undoStep(
    String personId,
    String stepId,
    DateTime on,
    DateTime lastTick,
    String updatedAt,
  ) => _undo(() async {
    final row = await _client
        .rpc<Object?>(
          'undo_step',
          params: {
            'p_person': personId,
            'p_step': stepId,
            'p_on': dayColumn(on),
            'p_last_tick': dayColumn(lastTick),
            'p_updated_at': updatedAt,
          },
        )
        .select(_columns)
        .single();
    return personFromRow(row);
  });

  /// The renewal on [renewal] unchecked again, back to [previous].
  Future<Person> undoLoyaltyCheck(
    String personId,
    DateTime renewal,
    DateTime? previous,
    String updatedAt,
  ) => _undo(() async {
    final row = await _client
        .rpc<Object?>(
          'undo_loyalty_check',
          params: {
            'p_person': personId,
            'p_renewal': dayColumn(renewal),
            'p_previous': previous == null ? null : dayColumn(previous),
            'p_updated_at': updatedAt,
          },
        )
        .select(_columns)
        .single();
    return personFromRow(row);
  });

  /// The undo functions refuse with P0002 when the person changed since.

  Future<Person> addDate(String personId, PersonDateDraft draft) =>
      guardPeople(() async {
        final row = await _client
            .from('person_date')
            .insert({
              'person_id': personId,
              'kind': draft.kind.name,
              'label': draft.label,
              'month': draft.month,
              'day': draft.day,
              'year': draft.year,
              'remind_ahead': draft.remindAhead,
            })
            .select()
            .single();
        return await _client
            .from(_table)
            .select(_columns)
            .eq('id', personId)
            .single()
            .then(personFromRow);
      });

  Future<Person> updateDate(
    String personId,
    String dateId,
    PersonDateDraft draft,
  ) =>
      guardPeople(() async {
        await _client.from('person_date').update({
          'kind': draft.kind.name,
          'label': draft.label,
          'month': draft.month,
          'day': draft.day,
          'year': draft.year,
          'remind_ahead': draft.remindAhead,
        }).eq('id', dateId);
        return await _client
            .from(_table)
            .select(_columns)
            .eq('id', personId)
            .single()
            .then(personFromRow);
      });

  Future<Person> deleteDate(String personId, String dateId) =>
      guardPeople(() async {
        await _client.from('person_date').delete().eq('id', dateId);
        return await _client
            .from(_table)
            .select(_columns)
            .eq('id', personId)
            .single()
            .then(personFromRow);
      });

  Future<Person> laterDate(String personId, String dateId, DateTime day) =>
      guardPeople(() async {
        await _client
            .from('person_date')
            .update({'later_until': dayColumn(day)}).eq('id', dateId);
        return await _client
            .from(_table)
            .select(_columns)
            .eq('id', personId)
            .single()
            .then(personFromRow);
      });

  Future<Person> checkDate(
    String dateId,
    DateTime occurrence,
    DateTime on,
    String text,
  ) =>
      guardPeople(() async {
        final row = await _client
            .rpc<Object?>(
              'check_person_date',
              params: {
                'p_date': dateId,
                'p_occurrence': dayColumn(occurrence),
                'p_on': dayColumn(on),
                'p_text': text,
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  Future<Person> undoDateCheck(
    String dateId,
    DateTime occurrence,
    DateTime? previous,
    DateTime? previousLater,
    String updatedAt,
  ) =>
      _undo(() async {
        final row = await _client
            .rpc<Object?>(
              'undo_check_person_date',
              params: {
                'p_date': dateId,
                'p_occurrence': dayColumn(occurrence),
                'p_previous': previous == null ? null : dayColumn(previous),
                'p_previous_later':
                    previousLater == null ? null : dayColumn(previousLater),
                'p_updated_at': updatedAt,
              },
            )
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  Future<T> _undo<T>(Future<T> Function() call) => guardPeople(() async {
    try {
      return await call();
    } on PostgrestException catch (e) {
      if (e.code == 'P0002') throw const UndoStale();
      rethrow;
    }
  });

  Future<Person> _write(String id, Map<String, dynamic> values) =>
      guardPeople(() async {
        final row = await _client
            .from(_table)
            .update(values)
            .eq('id', id)
            .select(_columns)
            .single();
        return personFromRow(row);
      });

  /// Rows deleted meanwhile are simply not returned.
  Future<List<Person>> _writeAll(
    List<String> ids,
    Map<String, dynamic> values,
  ) => guardPeople(() async {
    final rows = await _client
        .from(_table)
        .update(values)
        .inFilter('id', ids)
        .select(_columns);
    return rows.map(personFromRow).toList();
  });
}

final peopleRepositoryProvider = Provider<PeopleRepository>(
  (ref) => PeopleRepository(ref.watch(supabaseClientProvider)),
);

/// A refusal from the server is [PeopleFailure.unknown]; any other exception
/// on the way (socket, timeout, `http.ClientException`) is the connection.
/// Errors — bugs, a malformed row — are unknown.
PeopleFailure peopleFailureFrom(Object error) => switch (error) {
  final PeopleFailure failure => failure,
  PostgrestException() => PeopleFailure.unknown,
  final StorageException e when storageUnreachable(e) => PeopleFailure.network,
  // A refusal from Storage (too large, wrong type, a policy): not the
  // connection.
  StorageException() => PeopleFailure.unknown,
  FormatException() => PeopleFailure.unknown,
  Exception() => PeopleFailure.network,
  _ => PeopleFailure.unknown,
};

/// Runs [call] and turns whatever it throws into a [PeopleFailure]. Every
/// contacts repository goes through it. A bug is logged `SEVERE` (a Sentry
/// event), the connection `INFO` (a breadcrumb).
Future<T> guardPeople<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on UndoStale {
    rethrow;
  } on StepMoved {
    rethrow;
  } on EventDone {
    rethrow;
  } catch (error, stack) {
    final failure = peopleFailureFrom(error);
    switch (error) {
      // Thrown on purpose by a repository: nothing went wrong unexpectedly.
      case PeopleFailure():
        break;
      case _ when failure == PeopleFailure.network:
        _log.info('offline', error);
      // `details` can hold row values ("Key (email)=(…)"): never sent.
      case final PostgrestException e:
        _log.severe(
          '${e.code}: ${e.message}',
          PostgrestException(message: e.message, code: e.code),
          stack,
        );
      default:
        _log.severe('unexpected', error, stack);
    }
    throw failure;
  }
}

/// [call], with P0002 (not her current step any more) as [StepMoved].
Future<T> _onCurrentStep<T>(Future<T> Function() call) => guardPeople(() async {
  try {
    return await call();
  } on PostgrestException catch (e) {
    if (e.code == 'P0002') throw const StepMoved();
    rethrow;
  }
});

final _log = Logger('people');

const Map<ProspectStatus, String> _statusColumn = {
  ProspectStatus.interested: 'interested',
  ProspectStatus.thinking: 'thinking',
  ProspectStatus.notNow: 'not_now',
  ProspectStatus.noReply: 'no_reply',
};

final Map<String, ProspectStatus> _statusFromColumn = {
  for (final MapEntry(:key, :value) in _statusColumn.entries) value: key,
};

Person personFromRow(Map<String, dynamic> row) {
  final status = row['prospect_status'] as String?;
  return Person(
    id: row['id'] as String,
    name: row['name'] as String,
    stage:
        Stage.values.asNameMap()[row['stage']] ?? (throw PeopleFailure.unknown),
    prospectStatus: status == null
        ? null
        : _statusFromColumn[status] ?? (throw PeopleFailure.unknown),
    phone: _text(row['phone']),
    email: _text(row['email']),
    instagram: _text(row['instagram']),
    needs: _text(row['needs']),
    products: _text(row['products']),
    // The job became the bio (#430); the column kept its name, so the
    // released app reads and writes the same text.
    bio: _text(row['profession']),
    address: _text(row['address']),
    notes: _text(row['notes']),
    why: _text(row['why']),
    currentLevel: _text(row['current_level']),
    targetLevel: _text(row['target_level']),
    targetLevelBy: switch (row['target_level_by']) {
      // A bare date parses as local midnight.
      final String by => DateTime.parse(by),
      _ => null,
    },
    monthlyVolumeTarget: (row['monthly_volume_target'] as num?)?.toDouble(),
    ownGoal: _text(row['own_goal']),
    timeAvailable: _text(row['time_available']),
    wouldLoveTo: _text(row['would_love_to']),
    strengths: _text(row['strengths']),
    stuckOn: _text(row['stuck_on']),
    stageSince: DateTime.parse(row['stage_since'] as String),
    createdAt: DateTime.parse(row['created_at'] as String),
    updatedAt: row['updated_at'] as String?,
    place: switch ((row['workflow_id'], row['at_position'], row['last_tick'])) {
      (final String id, final num at, final String tick) => (
        workflowId: id,
        atPosition: at,
        // A bare date parses as local midnight, which is what a day is here.
        lastTick: DateTime.parse(tick),
      ),
      _ => null,
    },
    pausedAt: switch (row['paused_at']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
    currentStepId: row['current_step_id'] as String?,
    stepLabel: _text(row['step_label']),
    plannedEventId: row['planned_event_id'] as String?,
    needsNext: row['needs_next'] as bool? ?? false,
    dueOn: switch (row['due_on']) {
      // A bare date parses as local midnight, like last_tick.
      final String day => DateTime.parse(day),
      _ => null,
    },
    lastContactOn: switch (row['last_contact_on']) {
      // A bare date parses as local midnight, like due_on.
      final String day => DateTime.parse(day),
      _ => null,
    },
    photoPath: _text(row['photo_path']),
    loyaltySince: switch (row['loyalty_since']) {
      // A bare date parses as local midnight.
      final String day => DateTime.parse(day),
      _ => null,
    },
    loyaltyDay: row['loyalty_day'] as int?,
    loyaltyCheckedFor: switch (row['loyalty_checked_for']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    loyaltyLaterUntil: switch (row['loyalty_later_until']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    nextLaterUntil: switch (row['next_later_until']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    catchUpDismissedOn: switch (row['catch_up_dismissed_on']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    tagIds: {
      for (final link in (row['person_tag'] as List?) ?? const [])
        (link as Map<String, dynamic>)['tag_id'] as String,
    },
    dates: () {
      final rows = (row['person_date'] as List?) ?? const [];
      final dates = [
        for (final dateRow in rows)
          PersonDate(
            id: (dateRow as Map<String, dynamic>)['id'] as String,
            kind: DateKind.values.asNameMap()[dateRow['kind']] ??
                (throw PeopleFailure.unknown),
            label: _text(dateRow['label']),
            month: dateRow['month'] as int,
            day: dateRow['day'] as int,
            year: dateRow['year'] as int?,
            remindAhead: dateRow['remind_ahead'] as int?,
            checkedFor: switch (dateRow['checked_for']) {
              final String day => DateTime.parse(day),
              _ => null,
            },
            laterUntil: switch (dateRow['later_until']) {
              final String day => DateTime.parse(day),
              _ => null,
            },
            updatedAt: dateRow['updated_at'] as String,
          ),
      ];
      dates.sort((a, b) {
        final monthCmp = a.month.compareTo(b.month);
        return monthCmp != 0 ? monthCmp : a.day.compareTo(b.day);
      });
      return dates;
    }(),
  );
}

/// What an update writes: everything the user can edit, except the stage and
/// the workflow fields. Only [PeopleRepository.setStage] writes it, so a stale
/// copy never moves someone back (and into the history). Nor the photo: only
/// [PeopleRepository.setPhoto] writes it, so a stale copy never brings a
/// removed one back. Nor the LRP: only [PeopleRepository.setLoyalty] writes
/// it, with its history entry.
Map<String, dynamic> personToRow(Person person) => {
  'name': person.name.trim(),
  'prospect_status': _statusColumn[person.prospectStatus],
  'phone': _text(person.phone),
  'email': _text(person.email),
  'instagram': _text(person.instagram),
  'needs': _text(person.needs),
  'products': _text(person.products),
  'profession': _text(person.bio),
  'address': _text(person.address),
  'notes': _text(person.notes),
  'why': _text(person.why),
  'own_goal': _text(person.ownGoal),
  'time_available': _text(person.timeAvailable),
  'would_love_to': _text(person.wouldLoveTo),
  'strengths': _text(person.strengths),
  'stuck_on': _text(person.stuckOn),
  'current_level': _text(person.currentLevel),
  'target_level': _text(person.targetLevel),
  'target_level_by': switch (person.targetLevelBy) {
    final DateTime by => dayColumn(by),
    null => null,
  },
  'monthly_volume_target': person.monthlyVolumeTarget,
};

Map<String, dynamic> draftToRow(PersonDraft draft) => {
  'name': draft.name.trim(),
  'stage': draft.stage.name,
  'phone': _text(draft.phone),
  'email': _text(draft.email),
  'instagram': _text(draft.instagram),
};

/// Blank is absent, in both directions.
String? _text(Object? value) {
  final text = (value as String?)?.trim();
  return text == null || text.isEmpty ? null : text;
}

Map<String, dynamic> placeToRow(WorkflowPlace? place) => {
  'workflow_id': place?.workflowId,
  'at_position': place?.atPosition,
  'last_tick': place == null ? null : dayColumn(place.lastTick),
};

/// `yyyy-MM-dd`, what a `date` column takes; no locale involved.
String dayColumn(DateTime day) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${day.year}-${two(day.month)}-${two(day.day)}';
}

/// The five repeat columns of a task or reminder (#376, #486); all null
/// when it doesn't repeat.
Map<String, Object?> repeatColumns(Repeat? repeat) => {
  'repeat_every': repeat?.every,
  'repeat_unit': repeat?.unit.name,
  'repeat_from': repeat == null ? null : dayColumn(repeat.from),
  'repeat_until': switch (repeat?.until) {
    final until? => dayColumn(until),
    null => null,
  },
  'scheduled_on': repeat == null ? null : dayColumn(repeat.scheduledOn),
};

/// [repeatColumns] read back; null when it doesn't repeat.
Repeat? repeatFromRow(Map<String, dynamic> row) {
  DateTime? day(Object? column) =>
      column == null ? null : DateTime.parse(column as String);
  return switch (row['repeat_every']) {
    final int every => (
      every: every,
      unit: RepeatUnit.values.byName(row['repeat_unit'] as String),
      from: day(row['repeat_from'])!,
      until: day(row['repeat_until']),
      scheduledOn: day(row['scheduled_on'])!,
    ),
    _ => null,
  };
}
