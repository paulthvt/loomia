import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/core/photos/photo_repository.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/history_controller.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';

import '../../../core/photos/fake_photo_repository.dart';
import '../../auth/fake_auth_repository.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_activity_repository.dart';
import '../fake_people_repository.dart';

Person _person(
  String id,
  String name, {
  Stage stage = Stage.prospect,
  ProspectStatus? status,
  String? photoPath,
}) => Person(
  id: id,
  name: name,
  stage: stage,
  prospectStatus: status,
  photoPath: photoPath,
  stageSince: DateTime.utc(2026, 3, 4),
);

typedef _World = ({
  ProviderContainer container,
  FakePeopleRepository people,
  FakeActivityRepository activities,
  FakeAuthRepository auth,
  FakePhotoRepository photos,
});

_World _world(List<Person> people, {FakePeopleRepository? repository}) {
  final auth = FakeAuthRepository()
    ..session = true
    ..account = const Account(firstName: 'Pauline', email: 'p@example.com');
  addTearDown(auth.dispose);
  final activities = FakeActivityRepository();
  final book = (repository ?? FakePeopleRepository(people))
    ..activities = activities;
  final photos = FakePhotoRepository();
  final container = ProviderContainer.test(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      peopleRepositoryProvider.overrideWithValue(book),
      activityRepositoryProvider.overrideWithValue(activities),
      photoRepositoryProvider.overrideWithValue(photos),
    ],
  );
  return (
    container: container,
    people: book,
    activities: activities,
    auth: auth,
    photos: photos,
  );
}

/// The signed-in account's book, as the screens read it.
AsyncNotifierProvider<PeopleController, List<Person>> _book(
  ProviderContainer container,
) => peopleProvider(container.read(accountProvider)?.email);

List<String> _names(ProviderContainer container) => [
  for (final person in container.read(_book(container)).value!) person.name,
];

/// A reload whose answer was read before a write landed, and arrives after
/// it: what the server held when the query ran.
class _StaleListRepository extends FakePeopleRepository {
  _StaleListRepository(super.people);

  Completer<void>? hold;

  @override
  Future<List<Person>> list() async {
    final wait = hold;
    final snapshot = await super.list();
    if (wait != null) await wait.future;
    return snapshot;
  }
}

void main() {
  test('loads the book sorted by name, accents and case ignored', () async {
    final world = _world([
      _person('1', 'élodie'),
      _person('2', 'Bruno'),
      _person('3', 'Anne'),
    ]);

    await world.container.read(_book(world.container).future);

    expect(_names(world.container), ['Anne', 'Bruno', 'élodie']);
  });

  test('add keeps the list sorted and returns the new person', () async {
    final world = _world([_person('1', 'Anne'), _person('2', 'Chloé')]);
    await world.container.read(_book(world.container).future);

    final added = await world.container
        .read(_book(world.container).notifier)
        .add((
          name: 'Bruno',
          stage: Stage.customer,
          phone: null,
          email: null,
          instagram: null,
        ), today: DateTime(2026, 9, 28));

    expect(added.name, 'Bruno');
    expect(_names(world.container), ['Anne', 'Bruno', 'Chloé']);
  });

  test(
    'a corrected since re-reads the history, which the database moved',
    () async {
      final world = _world([_person('1', 'Anne')]);
      await world.container.read(_book(world.container).future);
      world.container.listen(historyProvider('1'), (_, _) {});
      await world.container.read(historyProvider('1').future);

      await world.container
          .read(_book(world.container).notifier)
          .save(_person('1', 'Anne'), stageSince: DateTime(2025, 6));
      await world.container.read(historyProvider('1').future);

      expect(
        world.activities.calls.where((call) => call == 'list(1)'),
        hasLength(2),
      );
    },
  );

  test('save replaces the person', () async {
    final world = _world([_person('1', 'Anne')]);
    await world.container.read(_book(world.container).future);

    await world.container
        .read(_book(world.container).notifier)
        .save(_person('1', 'Anne Martin'));

    expect(_names(world.container), ['Anne Martin']);
  });

  test('setLoyalty replaces the person and reloads their history', () async {
    final world = _world([_person('1', 'Anne')]);
    await world.container.read(_book(world.container).future);
    world.container.listen(historyProvider('1'), (_, _) {});
    expect(await world.container.read(historyProvider('1').future), isEmpty);

    await world.container
        .read(_book(world.container).notifier)
        .setLoyalty(
          world.container.read(_book(world.container)).value!.single,
          DateTime(2026, 10, 2),
          DateTime(2026, 10, 10),
        );

    expect(
      world.container.read(_book(world.container)).value!.single.loyaltySince,
      DateTime(2026, 10, 2),
    );
    final history = await world.container.read(historyProvider('1').future);
    expect(history.single.kind, ActivityKind.loyaltyStart);
  });

  test('remove drops the person', () async {
    final world = _world([_person('1', 'Anne'), _person('2', 'Bruno')]);
    await world.container.read(_book(world.container).future);

    await world.container.read(_book(world.container).notifier).remove(['1']);

    expect(_names(world.container), ['Bruno']);
  });

  test('remove drops everyone given, in one call', () async {
    final world = _world([
      _person('1', 'Anne'),
      _person('2', 'Bruno'),
      _person('3', 'Chloé'),
    ]);
    await world.container.read(_book(world.container).future);

    await world.container.read(_book(world.container).notifier).remove([
      '1',
      '3',
    ]);

    expect(_names(world.container), ['Bruno']);
    expect(world.people.calls.last, 'delete(1, 3)');
  });

  test('setTags writes once for everyone and keeps their new tags', () async {
    final world = _world([_person('1', 'Anne'), _person('2', 'Bruno')]);
    final book = _book(world.container);
    final people = await world.container.read(book.future);

    await world.container.read(book.notifier).setTags(people, {
      'lyon',
    }, const {});

    expect(world.people.calls.last, 'setTags(1, 2, +lyon, -)');
    expect(
      [for (final p in world.container.read(book).value!) p.tagIds],
      [
        {'lyon'},
        {'lyon'},
      ],
    );
  });

  test('setTags with nothing to change writes nothing', () async {
    final world = _world([_person('1', 'Anne')]);
    final book = _book(world.container);
    final people = await world.container.read(book.future);
    final before = world.people.calls.length;

    await world.container
        .read(book.notifier)
        .setTags(people, const {}, const {});

    expect(world.people.calls.length, before);
  });

  group('setPhoto', () {
    test('saves the new path and discards the old file', () async {
      final marie = _person('1', 'Marie', photoPath: 'u1/old');
      final world = _world([marie]);
      await world.container.read(_book(world.container).future);

      await world.container
          .read(_book(world.container).notifier)
          .setPhoto(marie, jpegBytes);

      expect(world.people.calls.last, 'setPhoto(1, u1/new)');
      expect(
        world.container.read(_book(world.container)).value!.single.photoPath,
        'u1/new',
      );
      expect(world.photos.calls, ['upload(image/jpeg)', 'discard(u1/old)']);
    });

    test('no bytes clears it and discards the file', () async {
      final marie = _person('1', 'Marie', photoPath: 'u1/old');
      final world = _world([marie]);
      await world.container.read(_book(world.container).future);

      await world.container
          .read(_book(world.container).notifier)
          .setPhoto(marie, null);

      expect(world.people.calls.last, 'setPhoto(1, null)');
      expect(
        world.container.read(_book(world.container)).value!.single.photoPath,
        isNull,
      );
      expect(world.photos.calls, ['discard(u1/old)']);
    });

    test('a failed write is a PeopleFailure, the new file discarded', () async {
      final marie = _person('1', 'Marie', photoPath: 'u1/old');
      final world = _world([marie]);
      await world.container.read(_book(world.container).future);
      world.people.failWith = PeopleFailure.network;

      await expectLater(
        world.container
            .read(_book(world.container).notifier)
            .setPhoto(marie, jpegBytes),
        throwsA(PeopleFailure.network),
      );

      expect(world.photos.calls, ['upload(image/jpeg)', 'discard(u1/new)']);
      expect(
        world.container.read(_book(world.container)).value!.single.photoPath,
        'u1/old',
      );
    });

    test('bytes that are no image: PeopleFailure.unknown', () async {
      final marie = _person('1', 'Marie');
      final world = _world([marie]);
      await world.container.read(_book(world.container).future);

      await expectLater(
        world.container
            .read(_book(world.container).notifier)
            .setPhoto(marie, Uint8List.fromList([0, 1, 2])),
        throwsA(PeopleFailure.unknown),
      );
    });
  });

  group('addPhotos', () {
    test('uploads each and saves its path', () async {
      final world = _world([
        _person('1', 'Anne'),
        _person('2', 'Bruno'),
        _person('3', 'Chloé'),
      ]);
      await world.container.read(_book(world.container).future);

      await world.container.read(_book(world.container).notifier).addPhotos({
        '1': jpegBytes,
        '3': jpegBytes,
      });

      expect(world.people.calls.where((call) => call.startsWith('setPhoto')), [
        'setPhoto(1, u1/new)',
        'setPhoto(3, u1/new)',
      ]);
      final book = world.container.read(_book(world.container)).value!;
      expect(
        [for (final person in book) person.photoPath],
        ['u1/new', null, 'u1/new'],
      );
    });

    test('a failed upload is left out, silently', () async {
      final world = _world([_person('1', 'Anne')]);
      await world.container.read(_book(world.container).future);
      world.photos.failWith = PeopleFailure.network;

      await world.container.read(_book(world.container).notifier).addPhotos({
        '1': jpegBytes,
      });

      expect(
        world.container.read(_book(world.container)).value!.single.photoPath,
        isNull,
      );
    });
  });

  test('remove discards the photos of the people removed', () async {
    final world = _world([
      _person('1', 'Anne', photoPath: 'u1/anne'),
      _person('2', 'Bruno'),
      _person('3', 'Chloé', photoPath: 'u1/chloe'),
    ]);
    await world.container.read(_book(world.container).future);

    await world.container.read(_book(world.container).notifier).remove([
      '1',
      '2',
    ]);
    await pumpEventQueue();

    expect(world.photos.calls, ['discard(u1/anne)']);
  });

  test('a failed remove discards nothing', () async {
    final world = _world([_person('1', 'Anne', photoPath: 'u1/anne')]);
    await world.container.read(_book(world.container).future);
    world.people.failWith = PeopleFailure.network;

    await expectLater(
      world.container.read(_book(world.container).notifier).remove(['1']),
      throwsA(PeopleFailure.network),
    );

    expect(world.photos.calls, isEmpty);
  });

  test('a failed save rethrows and keeps the list', () async {
    final world = _world([_person('1', 'Anne')]);
    await world.container.read(_book(world.container).future);
    world.people.failWith = PeopleFailure.network;

    await expectLater(
      world.container
          .read(_book(world.container).notifier)
          .save(_person('1', 'Changed')),
      throwsA(PeopleFailure.network),
    );
    await expectLater(
      world.container.read(_book(world.container).notifier).remove(['1']),
      throwsA(PeopleFailure.network),
    );

    expect(_names(world.container), ['Anne']);
  });

  test('setStatus shows the change before the save returns', () async {
    final world = _world([_person('1', 'Anne')]);
    await world.container.read(_book(world.container).future);
    world.people.gate = Completer<void>();

    final saving = world.container
        .read(_book(world.container).notifier)
        .setStatus(_person('1', 'Anne'), ProspectStatus.thinking);

    expect(
      world.container.read(_book(world.container)).value!.single.prospectStatus,
      ProspectStatus.thinking,
    );
    world.people.gate!.complete();
    await saving;
    expect(world.people.store['1']!.prospectStatus, ProspectStatus.thinking);
  });

  test('setStatus rolls back on failure and rethrows', () async {
    final world = _world([
      _person('1', 'Anne', status: ProspectStatus.interested),
    ]);
    await world.container.read(_book(world.container).future);
    world.people.failWith = PeopleFailure.network;

    await expectLater(
      world.container
          .read(_book(world.container).notifier)
          .setStatus(_person('1', 'Anne'), ProspectStatus.notNow),
      throwsA(PeopleFailure.network),
    );

    expect(
      world.container.read(_book(world.container)).value!.single.prospectStatus,
      ProspectStatus.interested,
    );
  });

  test('setStatus rolls back only its own change', () async {
    final world = _world([
      _person('1', 'Anne', status: ProspectStatus.interested),
    ]);
    await world.container.read(_book(world.container).future);
    final controller = world.container.read(_book(world.container).notifier);
    final first = Completer<void>();
    final second = Completer<void>();

    world.people
      ..gate = first
      ..failWith = PeopleFailure.network;
    final failing = controller.setStatus(
      _person('1', 'Anne'),
      ProspectStatus.thinking,
    );
    world.people
      ..gate = second
      ..failWith = null;
    final succeeding = controller.setStatus(
      _person('1', 'Anne'),
      ProspectStatus.notNow,
    );

    first.complete();
    await expectLater(failing, throwsA(PeopleFailure.network));
    second.complete();
    await succeeding;

    expect(
      world.container.read(_book(world.container)).value!.single.prospectStatus,
      ProspectStatus.notNow,
    );
  });

  test('switching account reloads and never shows the previous book', () async {
    final world = _world([_person('1', 'Anne')]);
    await world.container.read(_book(world.container).future);

    world.auth
      ..session = false
      ..account = null
      ..emit(AuthChange.signedOut);
    await Future<void>.delayed(Duration.zero);
    await world.container.read(_book(world.container).future);
    expect(world.container.read(_book(world.container)).value, isEmpty);

    world.people.store
      ..clear()
      ..['9'] = _person('9', 'Zoé');
    world.people.gate = Completer<void>();
    world.auth
      ..session = true
      ..account = const Account(firstName: 'Zoé', email: 'z@example.com')
      ..emit(AuthChange.signedIn);
    await Future<void>.delayed(Duration.zero);

    // Loading the new book: the old one is not on screen meanwhile.
    expect(world.container.read(_book(world.container)).hasValue, isFalse);
    world.people.gate!.complete();
    await world.container.read(_book(world.container).future);
    expect(_names(world.container), ['Zoé']);
  });

  test('the next account never inherits the book, even unwatched', () async {
    final world = _world([_person('1', 'Anne')]);
    // Read, not listened: nothing is watching the book when the user signs out,
    // as when they leave Contacts for Settings first.
    await world.container.read(_book(world.container).future);

    world.auth
      ..session = false
      ..account = null
      ..emit(AuthChange.signedOut);
    await Future<void>.delayed(Duration.zero);

    world.people.store.clear();
    world.people.failWith = PeopleFailure.network;
    world.auth
      ..session = true
      ..account = const Account(firstName: 'Zoé', email: 'z@example.com')
      ..emit(AuthChange.signedIn);
    await Future<void>.delayed(Duration.zero);

    final loading = world.container.read(_book(world.container));
    expect(loading.hasValue, isFalse);
    await expectLater(
      world.container.read(_book(world.container).future),
      throwsA(PeopleFailure.network),
    );
    final failed = world.container.read(_book(world.container));
    expect(failed.hasError, isTrue);
    expect(failed.hasValue, isFalse);
  });

  test('is stale a minute after the last load', () async {
    final world = _world([]);
    await world.container.read(_book(world.container).future);
    final controller = world.container.read(_book(world.container).notifier);
    final now = DateTime.now();

    expect(controller.isStaleAt(now), isFalse);
    expect(
      controller.isStaleAt(
        now.add(PeopleController.staleAfter + const Duration(seconds: 1)),
      ),
      isTrue,
    );
  });

  test(
    'moveTo takes what the server returns and reloads the history',
    () async {
      final world = _world([
        _person('p1', 'Marie', status: ProspectStatus.interested),
      ]);
      final book = _book(world.container);
      await world.container.read(book.future);
      world.container.listen(historyProvider('p1'), (_, _) {});
      await world.container.read(historyProvider('p1').future);
      final marie = world.container.read(book).value!.single;

      await world.container.read(book.notifier).moveTo([marie], Stage.customer);

      final moved = world.container.read(book).value!.single;
      expect(moved.stage, Stage.customer);
      expect(moved.prospectStatus, isNull);
      expect(moved.stageSince, DateTime.utc(2026, 9, 28));
      final history = await world.container.read(historyProvider('p1').future);
      expect(history.single.kind, ActivityKind.stage);
      expect(world.activities.calls, ['list(p1)', 'list(p1)']);
    },
  );

  test('moveTo moves everyone given in one call', () async {
    final world = _world([
      _person('p1', 'Marie'),
      _person('p2', 'Nina', stage: Stage.customer),
      _person('p3', 'Olga'),
    ]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final [marie, nina, _] = world.container.read(book).value!;

    await world.container.read(book.notifier).moveTo([marie, nina], Stage.team);

    expect(
      [for (final person in world.container.read(book).value!) person.stage],
      [Stage.team, Stage.team, Stage.prospect],
    );
    expect(world.people.calls.last, 'setStage(p1, p2, team)');
  });

  test('a failed moveTo rethrows and changes nothing', () async {
    final world = _world([_person('p1', 'Marie')]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    world.people.failWith = PeopleFailure.network;

    await expectLater(
      world.container.read(book.notifier).moveTo([marie], Stage.team),
      throwsA(PeopleFailure.network),
    );
    expect(world.container.read(book).value!.single.stage, Stage.prospect);
  });

  final samples = FakeWorkflowRepository.samples().first;
  final customer = FakeWorkflowRepository.samples()[2];
  final day = DateTime(2026, 9, 28);
  WorkflowPlace at(num position, {String workflowId = 'samples'}) =>
      (workflowId: workflowId, atPosition: position, lastTick: day);
  Person onSamples(num position, {DateTime? pausedAt}) => Person(
    id: 'p1',
    name: 'Marie',
    stage: Stage.prospect,
    stageSince: DateTime.utc(2026, 3, 4),
    place: at(position),
    pausedAt: pausedAt,
  );

  test('add starts the given workflow, due its first step today', () async {
    final world = _world([]);
    final book = _book(world.container);
    await world.container.read(book.future);

    final added = await world.container
        .read(book.notifier)
        .add(
          (
            name: 'Bruno',
            stage: Stage.prospect,
            phone: null,
            email: null,
            instagram: null,
          ),
          workflow: samples,
          today: day,
        );

    expect(added.place, at(1));
  });

  test('add with no workflow starts none', () async {
    final world = _world([]);
    final book = _book(world.container);
    await world.container.read(book.future);

    final added = await world.container.read(book.notifier).add((
      name: 'Bruno',
      stage: Stage.prospect,
      phone: null,
      email: null,
      instagram: null,
    ), today: day);

    expect(added.place, isNull);
  });

  test('addAll saves everyone in one call, sorted, on the workflow', () async {
    final world = _world([_person('1', 'Chloé')]);
    final book = _book(world.container);
    await world.container.read(book.future);

    PersonDraft draft(String name) => (
      name: name,
      stage: Stage.prospect,
      phone: null,
      email: null,
      instagram: null,
    );
    final added = await world.container
        .read(book.notifier)
        .addAll([draft('Denis'), draft('Anne')], workflow: samples, today: day);

    expect(world.people.calls.last, 'addAll(Denis, Anne)');
    expect(added.map((person) => person.place), [at(1), at(1)]);
    expect(_names(world.container), ['Anne', 'Chloé', 'Denis']);
  });

  test('moveTo writes the stage and what follows in one call', () async {
    final world = _world([onSamples(3)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;

    await world.container
        .read(book.notifier)
        .moveTo(
          [marie],
          Stage.customer,
          follow: (workflow: customer, firstDue: DateTime(2026, 10, 1)),
        );

    final moved = world.container.read(book).value!.single;
    expect(moved.stage, Stage.customer);
    expect(moved.place, (
      workflowId: 'new-customer',
      atPosition: 1,
      lastTick: DateTime(2026, 10, 1),
    ));
    expect(world.people.calls.last, 'setStage(p1, customer)');
  });

  test('moveTo with nothing to follow ends the workflow', () async {
    final world = _world([onSamples(3)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;

    await world.container.read(book.notifier).moveTo([marie], Stage.team);

    expect(world.container.read(book).value!.single.place, isNull);
  });

  test('setWorkflow changes the workflow and ends a pause', () async {
    final world = _world([onSamples(3, pausedAt: DateTime.utc(2026, 7, 12))]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    final health = FakeWorkflowRepository.samples()[1];

    await world.container
        .read(book.notifier)
        .setWorkflow([marie], (workflow: health, firstDue: day));

    final changed = world.container.read(book).value!.single;
    expect(changed.place?.workflowId, 'health');
    expect(changed.pausedAt, isNull);
  });

  test('setWorkflow changes everyone given in one call', () async {
    final world = _world([_person('p1', 'Marie'), _person('p2', 'Nina')]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final both = world.container.read(book).value!;

    await world.container.read(book.notifier).setWorkflow(both, (
      workflow: samples,
      firstDue: day,
    ));

    expect([
      for (final person in world.container.read(book).value!) person.place,
    ], everyElement(isNotNull));
    expect(world.people.calls.last, 'setPlace(p1, p2, samples)');
  });

  test('setWorkflow to nothing clears the place', () async {
    final world = _world([onSamples(3)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;

    await world.container.read(book.notifier).setWorkflow([marie], null);

    expect(world.container.read(book).value!.single.place, isNull);
    expect(world.people.calls.last, 'setPlace(p1, none)');
  });

  test('laterLoyalty and laterNext store their day', () async {
    final world = _world([
      Person(
        id: 'p1',
        name: 'Julie',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 9),
        loyaltySince: DateTime(2026, 9, 15),
        loyaltyDay: 15,
        place: (workflowId: 'w', atPosition: 1e9, lastTick: DateTime(2026, 12)),
      ),
    ]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final notifier = world.container.read(book.notifier);
    Person julie() => world.container.read(book).value!.single;

    await notifier.laterLoyalty(julie(), DateTime(2026, 12, 10));
    expect(julie().loyaltyLaterUntil, DateTime(2026, 12, 10));
    await notifier.laterNext(julie(), DateTime(2026, 12, 12));
    expect(julie().nextLaterUntil, DateTime(2026, 12, 12));
    expect(julie().loyaltyLaterUntil, DateTime(2026, 12, 10));

    // As person_step_label_reset: a new place clears what's next's later.
    await notifier.setWorkflow([julie()], null);
    expect(julie().nextLaterUntil, isNull);
    expect(world.people.calls.where((c) => c.startsWith('setLater')), [
      'setLater(p1:loyalty:2026-12-10)',
      'setLater(p1:next:2026-12-12)',
    ]);
  });

  test(
    'checkLoyalty records the renewal; setLoyaltyDay moves the day',
    () async {
      final world = _world([
        Person(
          id: 'p1',
          name: 'Julie',
          stage: Stage.customer,
          stageSince: DateTime.utc(2026, 9),
          loyaltySince: DateTime(2026, 9, 15),
          loyaltyDay: 15,
        ),
      ]);
      final book = _book(world.container);
      await world.container.read(book.future);
      final notifier = world.container.read(book.notifier);
      final julie = world.container.read(book).value!.single;

      await notifier.checkLoyalty(
        julie,
        DateTime(2026, 10, 15),
        DateTime(2026, 10, 13),
        "Julie's LRP renews Oct 15",
      );
      expect(
        world.container.read(book).value!.single.loyaltyCheckedFor,
        DateTime(2026, 10, 15),
      );
      expect(world.people.calls, contains('checkLoyalty(p1:2026-10-15)'));
      expect(world.activities.store.single.text, "Julie's LRP renews Oct 15");

      await notifier.setLoyaltyDay(julie, 20);
      expect(world.container.read(book).value!.single.loyaltyDay, 20);
    },
  );

  test('postponeStep puts an event step off to the day picked', () async {
    final booking = Workflow(
      id: 'new-customer',
      stage: Stage.customer,
      name: 'New customer',
      isDefault: true,
      steps: const [
        WorkflowStep(
          id: 'book',
          position: 1,
          label: 'Book the unboxing call',
          days: 0,
          eventWorkflowId: 'unboxing',
        ),
      ],
    );
    final world = _world([
      Person(
        id: 'p1',
        name: 'Julie',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 9),
        place: (
          workflowId: 'new-customer',
          atPosition: 1,
          lastTick: DateTime(2026, 10, 1),
        ),
      ),
    ]);
    world.people.workflows = [booking];
    final book = _book(world.container);
    await world.container.read(book.future);
    final julie = world.container.read(book).value!.single;
    final progress = progressOf(julie, booking)! as OnStep;

    await world.container
        .read(book.notifier)
        .postponeStep(julie, progress, DateTime(2026, 10, 20));

    expect(
      world.container.read(book).value!.single.dueOn,
      DateTime(2026, 10, 20),
    );
    expect(world.people.calls, contains('postponeStep(p1:book:2026-10-20)'));
  });

  test('renameStep gives her step her own name, blank takes it back', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final notifier = world.container.read(book.notifier);
    final marie = world.container.read(book).value!.single;

    await notifier.renameStep(marie, 'Drop them at her door');
    final renamed = world.container.read(book).value!.single;
    expect(renamed.stepLabel, 'Drop them at her door');
    expect((progressOf(renamed, samples)! as OnStep).label, renamed.stepLabel);

    await notifier.renameStep(renamed, null);
    expect(world.container.read(book).value!.single.stepLabel, isNull);
    expect(
      world.people.calls,
      containsAll([
        'renameStep(p1:Drop them at her door)',
        'renameStep(p1:null)',
      ]),
    );
  });

  test('skipStep moves past her step with no history entry', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final notifier = world.container.read(book.notifier);
    await notifier.renameStep(
      world.container.read(book).value!.single,
      'Drop them',
    );
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;

    await notifier.skipStep(marie, progress, DateTime(2026, 9, 30));

    final moved = world.container.read(book).value!.single;
    expect(moved.place, (
      workflowId: 'samples',
      atPosition: 3,
      lastTick: DateTime(2026, 9, 30),
    ));
    expect(moved.stepLabel, isNull);
    expect(world.people.calls, contains('skipStep(p1:samples-2)'));
    expect(world.activities.store, isEmpty);
  });

  test('completeStep moves to the next step and reloads the history', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    world.container.listen(historyProvider('p1'), (_, _) {});
    await world.container.read(historyProvider('p1').future);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;

    await world.container
        .read(book.notifier)
        .completeStep(marie, progress, DateTime(2026, 9, 30));

    final moved = world.container.read(book).value!.single;
    expect(moved.place, (
      workflowId: 'samples',
      atPosition: 3,
      lastTick: DateTime(2026, 9, 30),
    ));
    expect(world.people.calls, contains('completeStep(p1, samples-2)'));
    await world.container.read(historyProvider('p1').future);
    expect(world.activities.calls, ['list(p1)', 'list(p1)']);
  });

  test('a tick during a reload stays on screen', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;

    // Back in the app: the stale book reloads, slowly.
    final slow = Completer<void>();
    world.people.gate = slow;
    final reload = world.container.refresh(book.future);
    world.people.gate = null;

    await world.container
        .read(book.notifier)
        .completeStep(marie, progress, DateTime(2026, 9, 30));
    final afterTick = world.container
        .read(book)
        .value!
        .single
        .place
        ?.atPosition;

    slow.complete();
    await reload;
    final afterReload = world.container
        .read(book)
        .value!
        .single
        .place
        ?.atPosition;
    expect((afterTick, afterReload), (3, 3));
  });

  test('a reload read before a tick does not bring the row back', () async {
    final repository = _StaleListRepository([onSamples(2)]);
    final world = _world(const [], repository: repository);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;

    final slow = Completer<void>();
    repository.hold = slow;
    final reload = world.container.refresh(book.future);
    repository.hold = null;
    await world.container
        .read(book.notifier)
        .completeStep(marie, progress, DateTime(2026, 9, 30));

    slow.complete();
    await reload;
    await world.container.read(book.future);
    expect(world.container.read(book).value!.single.place?.atPosition, 3);
  });

  test('a reload read before a date tick does not bring it back', () async {
    const date = PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 3,
      day: 25,
      year: 1990,
      updatedAt: '2026-12-19T10:00:00+00:00',
    );
    final person = Person(
      id: 'p1',
      name: 'Marie',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 3, 4),
      dates: const [date],
    );
    final repository = _StaleListRepository([person]);
    final world = _world(const [], repository: repository);
    final book = _book(world.container);
    await world.container.read(book.future);
    final checked = person.withDates([
      PersonDate(
        id: 'd1',
        kind: DateKind.birthday,
        month: 3,
        day: 25,
        year: 1990,
        checkedFor: DateTime(2027, 3, 25),
        updatedAt: '2026-12-19T11:00:00+00:00',
      ),
    ]);
    repository.checkDateResult = checked.dates.single;

    final slow = Completer<void>();
    repository.hold = slow;
    final reload = world.container.refresh(book.future);
    repository.hold = null;
    await world.container
        .read(book.notifier)
        .checkDate(
          person,
          date,
          DateTime(2027, 3, 25),
          DateTime(2027, 3, 25),
          'Birthday',
        );
    repository.store['p1'] = checked;

    slow.complete();
    await reload;
    await world.container.read(book.future);
    expect(
      world.container.read(book).value!.single.dates.single.checkedFor,
      DateTime(2027, 3, 25),
    );
  });

  test('completeStep counts as contact once the book is back (#222)', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;

    await world.container
        .read(book.notifier)
        .completeStep(
          marie,
          progressOf(marie, samples)! as OnStep,
          DateTime(2026, 9, 30),
        );
    final [moved] = await world.container.read(book.future);

    expect(moved.lastContactOn, DateTime(2026, 9, 30));
    expect(moved.place?.atPosition, 3);
  });

  test('a stale tick is refused and changes nothing', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;
    // Ticked on another device in the meantime.
    world.people.store['p1'] = onSamples(3);

    await expectLater(
      world.container
          .read(book.notifier)
          .completeStep(marie, progress, DateTime(2026, 9, 30)),
      throwsA(PeopleFailure.unknown),
    );
    expect(world.container.read(book).value!.single.place?.atPosition, 2);
  });

  test('pause marks a prospect Not now; resume counts from today', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final notifier = world.container.read(book.notifier);

    await notifier.pause(world.container.read(book).value!.single);
    final paused = world.container.read(book).value!.single;
    expect(paused.pausedAt, isNotNull);
    expect(paused.prospectStatus, ProspectStatus.notNow);

    await notifier.resume(paused, DateTime(2026, 10, 5));
    final resumed = world.container.read(book).value!.single;
    expect(resumed.pausedAt, isNull);
    expect(resumed.place?.atPosition, 2);
    expect(resumed.place?.lastTick, DateTime(2026, 10, 5));
  });

  test('pause leaves a customer with no status', () async {
    final world = _world([
      Person(
        id: 'c1',
        name: 'Claire',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 3, 4),
        place: at(1, workflowId: 'new-customer'),
      ),
    ]);
    final book = _book(world.container);
    await world.container.read(book.future);

    await world.container
        .read(book.notifier)
        .pause(world.container.read(book).value!.single);

    final paused = world.container.read(book).value!.single;
    expect(paused.pausedAt, isNotNull);
    expect(paused.prospectStatus, isNull);
  });

  test('a failed write rethrows and changes nothing', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    await world.container.read(book.future);
    final notifier = world.container.read(book.notifier);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;
    world.people.failWith = PeopleFailure.network;

    for (final write in <Future<void> Function()>[
      () => notifier.completeStep(marie, progress, day),
      () => notifier.pause(marie),
      () => notifier.resume(marie, day),
      () => notifier.setWorkflow([marie], null),
      () => notifier.moveTo([marie], Stage.customer),
      () => notifier.add(
        (
          name: 'Bruno',
          stage: Stage.prospect,
          phone: null,
          email: null,
          instagram: null,
        ),
        workflow: samples,
        today: day,
      ),
    ]) {
      await expectLater(write(), throwsA(PeopleFailure.network));
    }
    // Person has no ==: the very same instance is still there.
    expect(world.container.read(book).value!.single, same(marie));
  });

  test('the book rebuilt while a step completes: no throw', () async {
    final world = _world([onSamples(2)]);
    final book = _book(world.container);
    world.container.listen(book, (_, _) {});
    await world.container.read(book.future);
    final marie = world.container.read(book).value!.single;
    final progress = progressOf(marie, samples)! as OnStep;
    world.people.gate = Completer<void>();

    final ticking = world.container
        .read(book.notifier)
        .completeStep(marie, progress, day);
    world.container.invalidate(book);
    world.people.gate!.complete();

    await ticking;
    final reloaded = await world.container.read(book.future);
    expect(reloaded.single.id, 'p1');
  });

  group('last contact', () {
    test('logging reloads the book, so last contact follows', () async {
      final world = _world([_person('p1', 'Marie')]);
      final book = _book(world.container);
      world.container.listen(historyProvider('p1'), (_, _) {});
      await world.container.read(book.future);
      await world.container.read(historyProvider('p1').future);
      world.people.calls.clear();

      await world.container.read(historyProvider('p1').notifier).add((
        kind: ActivityKind.call,
        happenedOn: DateTime(2026, 9, 29),
        text: 'Hi',
        amount: null,
      ));
      final reloaded = await world.container.read(book.future);

      expect(world.people.calls, ['list()']);
      expect(reloaded.single.lastContactOn, DateTime(2026, 9, 29));
    });

    test('deleting the entry reloads it back to nothing', () async {
      final world = _world([_person('p1', 'Marie')]);
      final book = _book(world.container);
      world.container.listen(historyProvider('p1'), (_, _) {});
      await world.container.read(book.future);
      await world.container.read(historyProvider('p1').future);
      final history = world.container.read(historyProvider('p1').notifier);
      await history.add((
        kind: ActivityKind.call,
        happenedOn: DateTime(2026, 9, 29),
        text: 'Hi',
        amount: null,
      ));
      await world.container.read(book.future);

      await history.remove(
        world.container.read(historyProvider('p1')).value!.single,
      );
      final reloaded = await world.container.read(book.future);

      expect(reloaded.single.lastContactOn, isNull);
    });

    test('a sheet closed while saving still reloads the book', () async {
      final world = _world([_person('p1', 'Marie')]);
      final book = _book(world.container);
      // The Log sheet is the history's only listener, as on Team.
      final sheet = world.container.listen(historyProvider('p1'), (_, _) {});
      await world.container.read(book.future);
      await world.container.read(historyProvider('p1').future);
      final gate = world.activities.gate = Completer<void>();

      final saving = world.container.read(historyProvider('p1').notifier).add((
        kind: ActivityKind.call,
        happenedOn: DateTime(2026, 9, 29),
        text: 'Hi',
        amount: null,
      ));
      sheet.close();
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await saving;
      final reloaded = await world.container.read(book.future);

      expect(reloaded.single.lastContactOn, DateTime(2026, 9, 29));
    });

    test('a stage change is no contact', () async {
      final world = _world([_person('p1', 'Marie')]);
      world.activities.recordStage('p1', Stage.team);

      final book = await world.container.read(_book(world.container).future);

      expect(book.single.lastContactOn, isNull);
    });
  });

  test('checkDate replaces the person in state', () async {
    const date = PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 3,
      day: 25,
      year: 1990,
      updatedAt: '2026-12-19T10:00:00+00:00',
    );

    final person = Person(
      id: 'p1',
      name: 'Marie',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 3, 4),
      dates: [date],
    );
    final w = _world([person]);
    addTearDown(w.container.dispose);

    final updatedPerson = Person(
      id: 'p1',
      name: 'Marie',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 3, 4),
      dates: [
        PersonDate(
          id: 'd1',
          kind: DateKind.birthday,
          month: 3,
          day: 25,
          year: 1990,
          checkedFor: DateTime(2026, 3, 25),
          updatedAt: '2026-12-19T11:00:00+00:00',
        ),
      ],
    );
    w.people.checkDateResult = updatedPerson.dates.single;

    final book = _book(w.container);
    await w.container
        .read(book.notifier)
        .checkDate(
          person,
          date,
          DateTime(2026, 3, 25),
          DateTime(2026, 3, 25),
          'Happy birthday!',
        );

    final state = w.container.read(book);
    expect(state.value, isNotNull);
    expect(state.value!.first.dates.first.checkedFor, DateTime(2026, 3, 25));
    expect(
      state.value!.first.dates.first.updatedAt,
      '2026-12-19T11:00:00+00:00',
    );
  });

  test(
    'the undo of a check sends the date the check returned (#677)',
    () async {
      const date = PersonDate(
        id: 'd1',
        kind: DateKind.birthday,
        month: 3,
        day: 25,
        year: 1990,
        updatedAt: '2026-12-19T10:00:00+00:00',
      );
      final person = Person(
        id: 'p1',
        name: 'Marie',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026, 3, 4),
        dates: const [date],
      );
      final w = _world([person]);
      addTearDown(w.container.dispose);
      final book = _book(w.container);
      await w.container.read(book.future);
      final controller = w.container.read(book.notifier);

      final after = await controller.checkDate(
        person,
        date,
        DateTime(2026, 3, 25),
        DateTime(2026, 3, 25),
        'Happy birthday!',
      );
      expect(after.dates.single.checkedFor, DateTime(2026, 3, 25));
      expect(after.dates.single.updatedAt, isNot(date.updatedAt));

      // The fake refuses an undo with another updatedAt, as the server does.
      await controller.undoDateCheck(
        person,
        after,
        date,
        DateTime(2026, 3, 25),
      );
      expect(
        w.container.read(book).value!.single.dates.single.checkedFor,
        isNull,
      );
      expect(w.people.calls.where((c) => c == 'list()'), hasLength(1));
    },
  );

  test('undoDateCheck replaces the person in state', () async {
    final date = PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 3,
      day: 25,
      year: 1990,
      checkedFor: DateTime(2026, 3, 25),
      updatedAt: '2026-12-19T11:00:00+00:00',
    );

    final person = Person(
      id: 'p1',
      name: 'Marie',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 3, 4),
      dates: [date],
    );

    final unchecked = Person(
      id: 'p1',
      name: 'Marie',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 3, 4),
      dates: [
        const PersonDate(
          id: 'd1',
          kind: DateKind.birthday,
          month: 3,
          day: 25,
          year: 1990,
          updatedAt: '2026-12-19T12:00:00+00:00',
        ),
      ],
    );

    final w = _world([person]);
    addTearDown(w.container.dispose);

    w.people.undoDateCheckResult = unchecked.dates.single;

    final book = _book(w.container);
    await w.container
        .read(book.notifier)
        .undoDateCheck(person, person, date, DateTime(2026, 3, 25));

    final state = w.container.read(book);
    expect(state.value, isNotNull);
    expect(state.value!.first.dates.first.checkedFor, isNull);
    expect(
      state.value!.first.dates.first.updatedAt,
      '2026-12-19T12:00:00+00:00',
    );
  });

  group('a date write is one request (#672)', () {
    const PersonDateDraft birthday = (
      kind: DateKind.birthday,
      label: null,
      month: 3,
      day: 25,
      year: null,
      remindAhead: 3,
    );

    test('a failed write leaves the book as it was', () async {
      final world = _world([_person('1', 'Anne')]);
      final book = _book(world.container);
      await world.container.read(book.future);
      world.people.failWith = PeopleFailure.network;

      await expectLater(
        world.container
            .read(book.notifier)
            .addDate(world.container.read(book).value!.single, birthday),
        throwsA(PeopleFailure.network),
      );
      expect(world.container.read(book).value!.single.dates, isEmpty);
    });

    test('add, update, later and delete patch the book, no reload', () async {
      final world = _world([_person('1', 'Anne')]);
      final book = _book(world.container);
      await world.container.read(book.future);
      final notifier = world.container.read(book.notifier);
      Person anne() => world.container.read(book).value!.single;
      world.people.calls.clear();

      await notifier.addDate(anne(), birthday);
      await notifier.addDate(anne(), (
        kind: DateKind.custom,
        label: 'Wedding',
        month: 1,
        day: 9,
        year: null,
        remindAhead: null,
      ));
      expect(anne().dates.map((d) => d.month), [1, 3]);
      final wedding = anne().dates.first;

      await notifier.updateDate(anne(), wedding.id, (
        kind: DateKind.custom,
        label: 'Wedding',
        month: 6,
        day: 15,
        year: 2015,
        remindAhead: 7,
      ));
      expect(anne().dates.map((d) => d.month), [3, 6]);
      await notifier.laterDate(
        anne(),
        anne().dates.last,
        DateTime(2026, 6, 14),
      );
      expect(anne().dates.last.laterUntil, DateTime(2026, 6, 14));
      await notifier.deleteDate(anne(), wedding.id);
      expect(anne().dates.map((d) => d.kind), [DateKind.birthday]);

      expect(world.people.calls, [
        'addDate(1)',
        'addDate(1)',
        'updateDate(${wedding.id})',
        'laterDate(${wedding.id})',
        'deleteDate(${wedding.id})',
      ]);
    });
  });
}
