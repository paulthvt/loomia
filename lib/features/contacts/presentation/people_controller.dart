import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/core/photos/photo_repository.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/domain/search_key.dart';
import 'package:loomia/features/contacts/presentation/history_controller.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';

/// One account's whole book, loaded once and kept in memory; every contacts
/// screen reads the signed-in one, `peopleProvider(account?.email)`. Sorted by
/// [searchKey] of the name.
///
/// Keyed by account because a rebuild carries the previous value into its
/// loading and error states: the next user must get a new instance, never the
/// last one rebuilt.
///
/// No automatic retry: a failed load shows its error with a Retry button.
// ponytail: a signed-out account's book stays in memory until the app
// restarts; dispose it on sign-out if that ever matters.
final peopleProvider =
    AsyncNotifierProvider.family<PeopleController, List<Person>, String?>(
      PeopleController.new,
      retry: (error, _) => null,
    );

class PeopleController extends AsyncNotifier<List<Person>> {
  PeopleController(this.owner);

  /// The email of the account whose book this is; null when signed out.
  final String? owner;

  /// How old the book may be before returning to the app reloads it. There is
  /// no realtime: this and pull to refresh are how other devices' changes
  /// arrive.
  static const Duration staleAfter = Duration(minutes: 1);

  DateTime? _loadedAt;

  /// Local patches so far. A load that saw one land while it was on its way
  /// may hold the server's answer from before it, so it reads again: back
  /// in the app, a tick made while the stale book reloads stays ticked.
  var _writes = 0;

  PeopleRepository get _repository => ref.read(peopleRepositoryProvider);

  @override
  Future<List<Person>> build() async {
    final repository = ref.watch(peopleRepositoryProvider);
    if (owner == null) {
      _loadedAt = null;
      return const [];
    }
    while (true) {
      final writes = _writes;
      final people = await repository.list();
      if (writes != _writes) continue;
      _loadedAt = clock.now();
      return _sorted(people);
    }
  }

  bool isStaleAt(DateTime now) {
    final loadedAt = _loadedAt;
    return loadedAt != null && now.difference(loadedAt) > staleAfter;
  }

  /// Starts [workflow], its first step due counted from [today]. No workflow
  /// (none seeded yet): starts none.
  Future<Person> add(
    PersonDraft draft, {
    Workflow? workflow,
    required DateTime today,
  }) async {
    final person = await _repository.add(
      draft,
      place: workflow == null
          ? null
          : start(workflow, firstDue: firstDueDefault(workflow, today)),
    );
    _change((people) => [...people, person]);
    return person;
  }

  /// The import: everyone in one write, on [workflow] like [add], in their
  /// stage since [stageSince]; null is now.
  Future<List<Person>> addAll(
    List<PersonDraft> drafts, {
    Workflow? workflow,
    required DateTime today,
    DateTime? stageSince,
  }) async {
    final added = await _repository.addAll(
      drafts,
      place: workflow == null
          ? null
          : start(workflow, firstDue: firstDueDefault(workflow, today)),
      stageSince: stageSince,
    );
    _change((people) => [...people, ...added]);
    return added;
  }

  /// [stageSince] corrects the day their stage began; null keeps it.
  Future<void> save(Person person, {DateTime? stageSince}) async {
    _replace(await _repository.update(person, stageSince: stageSince));
    // The database moved the latest stage entry with it.
    if (stageSince != null && ref.mounted) {
      ref.invalidate(historyProvider(person.id));
    }
  }

  /// Moves all of [people] in one write. Waits for the server, which decides
  /// [Person.stageSince] and the status, and writes the history entries that
  /// are then reloaded. [follow] travels in the same update; null is "Nothing
  /// for now". A failure rethrows and changes nothing.
  Future<void> moveTo(
    List<Person> people,
    Stage stage, {
    FollowWith? follow,
  }) async {
    _replaceAll(
      await _repository.setStage(_ids(people), stage, place: _placeFor(follow)),
    );
    if (!ref.mounted) return;
    for (final person in people) {
      ref.invalidate(historyProvider(person.id));
    }
  }

  /// Corrects the day their stage began, to [day] (local midnight). The
  /// database moves the latest stage entry with it, so the history reloads.
  Future<void> setStageSince(Person person, DateTime day) async {
    _replace(await _repository.setStageSince(person.id, day));
    if (ref.mounted) ref.invalidate(historyProvider(person.id));
  }

  /// Starts their LRP on [since], moves it there, or stops it ([since] null,
  /// on [today]). The server writes the history entry, so it reloads.
  Future<void> setLoyalty(
    Person person,
    DateTime? since,
    DateTime today,
  ) async {
    _replace(await _repository.setLoyalty(person.id, since, today));
    if (ref.mounted) ref.invalidate(historyProvider(person.id));
  }

  /// Not now on Catch up for [people], on [day]: out of it for a month
  /// (#481). Null takes it back, for Undo: anyone shown had none in the last
  /// month, so none at all reads the same.
  Future<void> dismissCatchUp(List<Person> people, DateTime? day) async =>
      _replaceAll(await _repository.dismissCatchUp(_ids(people), day));

  /// Later on their renewal from Today: asked again on [day].
  Future<void> laterLoyalty(Person person, DateTime day) async =>
      _replace(await _repository.setLater(person.id, loyalty: day));

  /// Later on what comes next for them: asked again on [day].
  Future<void> laterNext(Person person, DateTime day) async =>
      _replace(await _repository.setLater(person.id, next: day));

  /// Their LRP renews on [day] of the month.
  Future<void> setLoyaltyDay(Person person, int day) async =>
      _replace(await _repository.setLoyaltyDay(person.id, day));

  /// Ticks the LRP renewal on [renewal] from Today; [text] is the entry.
  /// Returns them as checked: their `updatedAt` is the undo's (#372).
  Future<Person> checkLoyalty(
    Person person,
    DateTime renewal,
    DateTime today,
    String text,
  ) async {
    final checked = await _repository.checkLoyalty(
      person.id,
      renewal,
      today,
      text,
    );
    _replace(checked);
    if (ref.mounted) ref.invalidate(historyProvider(person.id));
    return checked;
  }

  /// Takes back [checkLoyalty]: [before] as it was, [after] as it returned.
  Future<void> undoLoyaltyCheck(
    Person before,
    Person after,
    DateTime renewal,
  ) async {
    _replace(
      await _repository.undoLoyaltyCheck(
        before.id,
        renewal,
        before.loyaltyCheckedFor,
        after.updatedAt!,
      ),
    );
    if (ref.mounted) ref.invalidate(historyProvider(before.id));
  }

  // Each write is one request; the person is patched here, not reloaded, so
  // a saved date is never reported as failed.
  Future<void> addDate(Person person, PersonDateDraft draft) async {
    final added = await _repository.addDate(person.id, draft);
    _changeDates(person.id, (dates) => [...dates, added]);
  }

  Future<void> updateDate(
    Person person,
    String dateId,
    PersonDateDraft draft,
  ) async {
    _putDate(person.id, await _repository.updateDate(dateId, draft));
  }

  Future<void> deleteDate(Person person, String dateId) async {
    await _repository.deleteDate(dateId);
    _changeDates(
      person.id,
      (dates) => [
        for (final date in dates)
          if (date.id != dateId) date,
      ],
    );
  }

  Future<void> laterDate(Person person, PersonDate date, DateTime day) async {
    _putDate(person.id, await _repository.laterDate(date.id, day));
  }

  void _putDate(String personId, PersonDate saved) => _changeDates(
    personId,
    (dates) => [for (final date in dates) date.id == saved.id ? saved : date],
  );

  void _changeDates(
    String personId,
    List<PersonDate> Function(List<PersonDate> dates) change,
  ) => _change(
    (people) => [
      for (final other in people)
        other.id == personId ? other.withDates(change(other.dates)) : other,
    ],
  );

  Future<Person> checkDate(
    Person person,
    PersonDate date,
    DateTime occurrence,
    DateTime on,
    String text,
  ) async {
    final checked = await _repository.checkDate(date.id, occurrence, on, text);
    _putDate(person.id, checked);
    if (ref.mounted) ref.invalidate(historyProvider(person.id));
    // What the undo reads: the date's updatedAt after the check.
    return person.withDates([
      for (final other in person.dates)
        other.id == checked.id ? checked : other,
    ]);
  }

  Future<void> undoDateCheck(
    Person before,
    Person after,
    PersonDate date,
    DateTime occurrence,
  ) async {
    final beforeDate = before.dates.firstWhere((d) => d.id == date.id);
    final afterDate = after.dates.firstWhere((d) => d.id == date.id);
    _putDate(
      before.id,
      await _repository.undoDateCheck(
        date.id,
        occurrence,
        beforeDate.checkedFor,
        beforeDate.laterUntil,
        afterDate.updatedAt,
      ),
    );
    if (ref.mounted) ref.invalidate(historyProvider(before.id));
  }

  /// Change workflow, for all of [people] in one write; null is "Nothing for
  /// now".
  Future<void> setWorkflow(List<Person> people, FollowWith? follow) async {
    _replaceAll(await _repository.setPlace(_ids(people), _placeFor(follow)));
  }

  /// Adds [add] to and removes [remove] from all of [people], in one write
  /// (#332). Nothing to change: no write.
  Future<void> setTags(
    List<Person> people,
    Set<String> add,
    Set<String> remove,
  ) async {
    if (add.isEmpty && remove.isEmpty) return;
    _replaceAll(await _repository.setTags(_ids(people), add, remove));
  }

  /// Ticks [progress]'s step on [today]: a history entry, and the next step.
  /// Returns them as moved: their `updatedAt` is the undo's (#372).
  Future<Person> completeStep(
    Person person,
    OnStep progress,
    DateTime today,
  ) async {
    final moved = await _repository.completeStep(
      person.id,
      progress.step.id,
      today,
    );
    _replace(moved);
    if (!ref.mounted) return moved;
    // The row's step and day are right, but its last contact was read
    // before the step's history entry (the RPC's own snapshot, #222): the
    // book reloads behind for it.
    ref
      ..invalidate(historyProvider(person.id))
      ..invalidateSelf();
    return moved;
  }

  /// Takes back [completeStep]: [before] as it was, [after] as it returned.
  Future<void> undoStep(
    Person before,
    Person after,
    OnStep progress,
    DateTime today,
  ) async {
    _replace(
      await _repository.undoStep(
        before.id,
        progress.step.id,
        today,
        before.place!.lastTick,
        after.updatedAt!,
      ),
    );
    if (!ref.mounted) return;
    ref
      ..invalidate(historyProvider(before.id))
      ..invalidateSelf();
  }

  /// Her own name for her current step; null or blank takes it back.
  Future<void> renameStep(Person person, String? label) async =>
      _replace(await _repository.renameStep(person.id, label));

  /// Moves past [progress]'s step, no history entry; the next counts from
  /// [today].
  Future<void> skipStep(Person person, OnStep progress, DateTime today) async =>
      _replace(await _repository.skipStep(person.id, progress.step.id, today));

  /// Later on her current step: due on [until].
  Future<void> postponeStep(
    Person person,
    OnStep progress,
    DateTime until,
  ) async => _replace(
    await _repository.postponeStep(person.id, progress.step.id, until),
  );

  /// Hides the next step; a prospect also becomes Not now.
  Future<void> pause(Person person) async {
    _replace(
      await _repository.pause(
        person.id,
        clock.now(),
        notNow: person.stage == Stage.prospect,
      ),
    );
  }

  /// The same step comes back, due counted from [today].
  Future<void> resume(Person person, DateTime today) async {
    _replace(await _repository.resume(person.id, today));
  }

  static WorkflowPlace? _placeFor(FollowWith? follow) =>
      follow == null ? null : start(follow.workflow, firstDue: follow.firstDue);

  /// All of [ids] in one write.
  /// Their photos' files go after the rows, best effort.
  Future<void> remove(List<String> ids) async {
    final photos = ref.read(photoRepositoryProvider);
    final paths = [for (final id in ids) ?_find(id)?.photoPath];
    await _repository.delete(ids);
    unawaited(photos.discard(paths));
    _change((people) => [...people.where((other) => !ids.contains(other.id))]);
    // The database also took them off their events: the calendar's counts
    // are stale until it reads them again.
    if (ref.mounted) ref.invalidate(eventsProvider(owner));
  }

  /// [bytes] null removes it. The old file goes once the new path is saved;
  /// a failed save discards the new one. Throws [PeopleFailure] only.
  Future<void> setPhoto(Person person, Uint8List? bytes) => guardPeople(
    () => swapPhoto(
      ref.read(photoRepositoryProvider),
      bytes: bytes,
      old: (_find(person.id) ?? person).photoPath,
      write: (path) async =>
          _replace(await _repository.setPhoto(person.id, path)),
    ),
  );

  /// Photos for people just added, by person id: four at a time, in the
  /// background. One that fails is left out; that person keeps initials.
  Future<void> addPhotos(Map<String, Uint8List> photos) async {
    final storage = ref.read(photoRepositoryProvider);
    final people = _repository;
    final queue = photos.entries.toList();
    for (var at = 0; at < queue.length; at += 4) {
      await Future.wait([
        for (final MapEntry(key: id, value: bytes) in queue.skip(at).take(4))
          swapPhoto(
            storage,
            bytes: bytes,
            old: null,
            write: (path) async => _replace(await people.setPhoto(id, path)),
          ).catchError((Object _) {}),
      ]);
      // Signed out meanwhile: the rest is not theirs to upload any more.
      if (!ref.mounted) return;
    }
  }

  static List<String> _ids(List<Person> people) => [
    for (final person in people) person.id,
  ];

  /// Shown at once, saved behind. A failure puts the previous status back —
  /// unless a newer tap has replaced this one meanwhile — and rethrows.
  Future<void> setStatus(Person person, ProspectStatus? status) async {
    final before = _find(person.id)?.prospectStatus;
    _setStatusLocally(person.id, status);
    try {
      await _repository.update((_find(person.id) ?? person).withStatus(status));
    } catch (_) {
      if (_find(person.id)?.prospectStatus == status) {
        _setStatusLocally(person.id, before);
      }
      rethrow;
    }
  }

  Person? _find(String id) =>
      state.value?.where((person) => person.id == id).firstOrNull;

  void _replace(Person saved) => _replaceAll([saved]);

  void _replaceAll(List<Person> saved) {
    final byId = {for (final person in saved) person.id: person};
    _change((people) => [for (final other in people) byId[other.id] ?? other]);
  }

  void _setStatusLocally(String id, ProspectStatus? status) => _change(
    (people) => [
      for (final other in people)
        other.id == id ? other.withStatus(status) : other,
    ],
  );

  void _change(List<Person> Function(List<Person> people) change) {
    // Rebuilt or disposed while a save was in flight: the new build has the
    // truth. Checked first: reading state once unmounted throws.
    if (!ref.mounted) return;
    final people = state.value;
    if (people == null) return;
    _writes++;
    state = AsyncData(_sorted(change(people)));
  }

  static List<Person> _sorted(Iterable<Person> people) =>
      [...people]
        ..sort((a, b) => searchKey(a.name).compareTo(searchKey(b.name)));
}
