import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/shell/floating_nav_bar.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/core/ui/avatar_control.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/loomia_dialog.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/section_header.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/contact_details.dart';
import 'package:loomia/features/contacts/presentation/contact_list.dart';
import 'package:loomia/features/contacts/presentation/contact_page.dart';
import 'package:loomia/features/contacts/presentation/history_section.dart';
import 'package:loomia/features/contacts/presentation/next_step_section.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_harness.dart';
import '../../../core/photos/fake_photo_picker.dart';
import '../../../core/photos/fake_photo_repository.dart';
import '../../auth/fake_auth_repository.dart';
import '../../tasks/fake_task_repository.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_activity_repository.dart';
import '../fake_people_repository.dart';

final _marie = Person(
  id: 'p1',
  name: 'Marie Dupont',
  stage: Stage.prospect,
  prospectStatus: ProspectStatus.thinking,
  phone: '06 12 34 56 78',
  stageSince: DateTime.utc(2026, 3, 4),
);

final _lucas = Person(
  id: 'p2',
  name: 'Lucas Martin',
  stage: Stage.customer,
  stageSince: DateTime.utc(2026, 5, 1),
);

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

Activity _note(String id, String text, int day) => Activity(
  id: id,
  personId: 'p1',
  kind: ActivityKind.note,
  happenedOn: DateTime(2026, 9, day),
  text: text,
  createdAt: DateTime.utc(2026, 9, day, 12),
);

Activity _event(
  String id,
  String text,
  int day, {
  String? eventId,
  List<ReportEntry>? report,
}) => Activity(
  id: id,
  personId: 'p1',
  kind: ActivityKind.event,
  happenedOn: DateTime(2026, 9, day),
  text: text,
  createdAt: DateTime.utc(2026, 9, day, 12),
  eventId: eventId,
  report: report,
);

const _mentoring = [
  (label: 'Topics', text: 'Her start, her first orders\nand the workshop'),
  (label: 'Blockers', text: ''),
  (label: 'To do', text: 'Pick her kit'),
];

Person _marieOn(num position, {DateTime? pausedAt}) => Person(
  id: 'p1',
  name: 'Marie Dupont',
  stage: Stage.prospect,
  phone: '06 12 34 56 78',
  stageSince: DateTime.utc(2026, 3, 4),
  place: (workflowId: 'samples', atPosition: position, lastTick: today()),
  pausedAt: pausedAt,
);

/// A task about Marie, due [inDays] from today.
Task _aboutMarie(String id, String title, int inDays) => Task(
  id: id,
  title: title,
  note: null,
  dueOn: addDays(today(), inDays),
  doneOn: null,
  createdAt: DateTime.utc(2026),
  personId: 'p1',
);

/// The custom actions on [finder]'s semantics node, a tap hint included.
List<CustomSemanticsAction> _customActions(
  WidgetTester tester,
  Finder finder,
) => [
  for (final id
      in tester
              .getSemantics(finder)
              .getSemanticsData()
              .customSemanticsActionIds ??
          const <int>[])
    CustomSemanticsAction.getAction(id)!,
];

/// The page's own ⋯; a card's reads "More for …".
final pageMore = find.byTooltip('More');

void main() {
  late FakePeopleRepository people;
  late FakeActivityRepository activities;
  late FakeTaskRepository tasks;
  late FakePhotoRepository photos;
  late FakePhotoPicker picker;
  late ProviderContainer container;

  setUp(() {
    photos = FakePhotoRepository();
    picker = FakePhotoPicker(jpegBytes);
    activities = FakeActivityRepository();
    tasks = FakeTaskRepository();
    people = FakePeopleRepository([_marie, _lucas])..activities = activities;
  });

  Future<void> openContacts(
    WidgetTester tester, {
    Size size = _phone,
    FakeWorkflowRepository? workflows,
    FakeAuthRepository? auth,
  }) async {
    container = await pumpLoomia(
      tester,
      size: size,
      auth: auth,
      people: people,
      activities: activities,
      tasks: tasks,
      workflows: workflows,
      photos: photos,
      picker: picker,
    );
    container.read(routerProvider).go(Routes.contacts);
    await tester.pumpAndSettle();
  }

  Future<void> openMarie(
    WidgetTester tester, {
    FakeWorkflowRepository? workflows,
    FakeAuthRepository? auth,
  }) async {
    await openContacts(tester, workflows: workflows, auth: auth);
    await tester.tap(find.text('Marie Dupont'));
    await tester.pumpAndSettle();
  }

  group('photo', () {
    Future<void> choose(WidgetTester tester) async {
      await tester.tap(find.byType(AvatarControl));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photo'));
      await tester.pumpAndSettle();
    }

    testWidgets('choosing one uploads it and saves its path', (tester) async {
      await openMarie(tester);

      await choose(tester);

      expect(photos.calls, contains('upload(image/jpeg)'));
      expect(people.calls, contains('setPhoto(${_marie.id}, u1/new)'));
      await tester.tap(find.byType(AvatarControl));
      await tester.pumpAndSettle();
      expect(find.text('Remove photo'), findsOneWidget);
    });

    testWidgets('cancelling the picker uploads nothing', (tester) async {
      picker.picked = null;
      await openMarie(tester);

      await choose(tester);

      expect(picker.picks, 1);
      expect(photos.calls.where((call) => call.startsWith('upload')), isEmpty);
    });

    testWidgets('a failed save says so and discards the upload', (
      tester,
    ) async {
      await openMarie(tester);
      people.failWith = PeopleFailure.network;

      await choose(tester);

      expect(
        find.text("Couldn't save. Check your connection and try again."),
        findsOneWidget,
      );
      expect(photos.calls, contains('discard(u1/new)'));
    });
  });

  /// HISTORY sits below the fold on a phone, and the list builds lazily.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.descendant(
        of: find.byType(ContactDetails),
        matching: find.byType(Scrollable),
      ),
    );
    // The last jump lays out on the next frame.
    await tester.pump();
  }

  testWidgets('a failed load shows Retry, which loads the list', (
    tester,
  ) async {
    people.failWith = PeopleFailure.network;
    await openContacts(tester);

    expect(find.text("You're offline"), findsOneWidget);
    people.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Marie Dupont'), findsOneWidget);
  });

  testWidgets('refresh failure keeps the list', (tester) async {
    await openContacts(tester);
    people.failWith = PeopleFailure.network;

    await tester.fling(find.byType(ContactList), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Marie Dupont'), findsOneWidget);
    expect(
      find.text("Couldn't refresh. You're seeing the last loaded list."),
      findsOneWidget,
    );
    expect(find.text("You're offline"), findsNothing);
  });

  testWidgets('the + opens the new person', (tester) async {
    await openContacts(tester);

    await tester.tap(find.byTooltip('New person'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'Name'),
        matching: find.byType(TextFormField),
      ),
      'Chloé',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactPage), findsOneWidget);
    expect(find.text('Chloé'), findsOneWidget);
  });

  testWidgets('search with the keyboard open keeps the hero clear of the '
      'status bar and the rows in view', (tester) async {
    const statusBar = 24.0;
    // The user's phone's keyboard; at 300 the field still fit the doubly
    // shrunk list without scrolling the hero up.
    const keyboard = 360.0;
    await openContacts(tester);
    final ratio = tester.view.devicePixelRatio;
    tester.view.padding = FakeViewPadding(top: statusBar * ratio);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * ratio);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('Contacts').first).dy,
      greaterThanOrEqualTo(statusBar),
    );
    final row = tester.getRect(find.text('Marie Dupont'));
    expect(row.bottom, lessThanOrEqualTo(_phone.height - keyboard));
    expect(tester.getBottomLeft(find.byType(TextField)).dy, lessThan(row.top));
  });

  testWidgets('a SnackBar with the keyboard open sits above it', (
    tester,
  ) async {
    const keyboard = 360.0;
    await openContacts(tester);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboard * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();

    ScaffoldMessenger.of(tester.element(find.byType(ContactList)))
        .showSnackBar(const SnackBar(content: Text('Not saved')));
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byType(SnackBar)).bottom,
      lessThanOrEqualTo(_phone.height - keyboard),
    );
  });

  testWidgets('missing person', (tester) async {
    final container = await pumpLoomia(tester, size: _phone, people: people);
    container.read(routerProvider).go(Routes.contactLocation('gone'));
    await tester.pumpAndSettle();

    expect(find.text("This person isn't here anymore"), findsOneWidget);
    await tester.tap(find.text('Back to contacts'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactList), findsOneWidget);
  });

  testWidgets('delete returns to the list without the person', (tester) async {
    await openMarie(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactList), findsOneWidget);
    expect(find.text('Marie Dupont'), findsNothing);
    expect(people.store.containsKey('p1'), isFalse);
  });

  testWidgets('delete never shows the missing state while leaving', (
    tester,
  ) async {
    await openMarie(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    // Every frame of the pop, not just the settled one.
    do {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text("This person isn't here anymore"), findsNothing);
    } while (tester.binding.hasScheduledFrame);

    expect(find.byType(ContactList), findsOneWidget);
    expect(people.store.containsKey('p1'), isFalse);
  });

  testWidgets('delete from a deep link replaces the page and deletes', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: _phone, people: people);
    container.read(routerProvider).go(Routes.contactLocation('p1'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactList), findsOneWidget);
    expect(people.store.containsKey('p1'), isFalse);
  });

  testWidgets('a failed delete says so and keeps the person', (tester) async {
    await openMarie(tester);
    people.failWith = PeopleFailure.unknown;

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Marie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    expect(find.text('Marie Dupont'), findsOneWidget);
  });

  testWidgets('a failed status change reverts with a SnackBar', (tester) async {
    await openMarie(tester);
    people.failWith = PeopleFailure.network;

    await tester.tap(find.widgetWithText(ChoiceChip, 'Interested'));
    await tester.pumpAndSettle();

    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Thinking about it').selected, isTrue);
    expect(chip('Interested').selected, isFalse);
    expect(
      find.text('Couldn\'t save. Check your connection and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('moving someone updates the header and the history', (
    tester,
  ) async {
    await openMarie(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to customers'));
    await tester.pumpAndSettle();
    expect(find.text('Marie is now a customer'), findsOneWidget);
    expect(
      find.text(
        'Everything you noted stays with them. Where it stands is cleared.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Move to customers'));
    await tester.pumpAndSettle();

    expect(find.text('Customer since September 2026'), findsOneWidget);
    await reveal(tester, find.text('Became a customer'));
    expect(find.text('Became a customer'), findsOneWidget);
  });

  testWidgets('a failed move keeps the sheet open and the stage', (
    tester,
  ) async {
    await openMarie(tester);
    people.failWith = PeopleFailure.network;

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to team'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Move to team'));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't save. Check your connection and try again."),
      findsOneWidget,
    );
    expect(find.text('Marie is now on your team'), findsOneWidget);
    expect(find.text('Prospect since March 2026'), findsOneWidget);
  });

  testWidgets('the latest 3 entries; See all shows the rest in place', (
    tester,
  ) async {
    activities.store.addAll([
      _note('a1', 'First call', 1),
      _note('a2', 'Sent the price list', 5),
      _note('a3', 'Ordered the cream', 10),
      _note('a4', 'Asked about delivery', 15),
    ]);
    await openMarie(tester);

    await reveal(tester, find.text('See all 4'));
    expect(find.text('Asked about delivery'), findsOneWidget);
    expect(find.text('First call'), findsNothing);
    await tester.tap(find.text('See all 4'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('First call'));
    expect(find.text('See all 4'), findsNothing);
  });

  testWidgets('nothing logged yet', (tester) async {
    await openMarie(tester);

    await reveal(tester, find.text('Nothing logged yet.'));
    expect(find.text('Nothing logged yet.'), findsOneWidget);
  });

  testWidgets('a failed history load has its own Retry', (tester) async {
    activities.failWith = PeopleFailure.network;
    await openMarie(tester);

    await reveal(tester, find.text("You're offline."));
    // The rest of the page still works: scroll back up to the header.
    await tester.scrollUntilVisible(
      find.text('Marie Dupont'),
      -300,
      scrollable: find.descendant(
        of: find.byType(ContactDetails),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Marie Dupont'), findsOneWidget);
    await reveal(tester, find.text('Try again'));
    activities.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text("You're offline."), findsNothing);
    expect(find.text('Nothing logged yet.'), findsOneWidget);
  });

  testWidgets('Retry on the history shows the spinner, not the error', (
    tester,
  ) async {
    activities.failWith = PeopleFailure.network;
    await openMarie(tester);
    await reveal(tester, find.text("You're offline."));

    activities
      ..failWith = null
      ..gate = Completer<void>();
    await tester.tap(find.text('Try again'));
    await tester.pump();
    // The error fades out over the spinner (#384).
    await tester.pump(AppMotion.quick);
    await tester.pump(AppMotion.quick);

    expect(find.text("You're offline."), findsNothing);
    expect(
      find.descendant(
        of: find.byType(HistorySection),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    activities.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Nothing logged yet.'), findsOneWidget);
  });

  testWidgets('a logged entry grows in once the sheet has closed, a deleted '
      'one folds away (#384)', (tester) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);
    double grown(String text) => tester
        .widget<SizeTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(SizeTransition),
              )
              .first,
        )
        .sizeFactor
        .value;

    // The header's ⋯ scrolls away above History: log from its Add.
    await reveal(tester, find.text('Ordered the cream'));
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionHeader, 'History'),
        matching: find.text('Add'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'What happened'),
        matching: find.byType(TextFormField),
      ),
      'Met at the market',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // The sheet is still closing: the entry waits, folded.
    expect(grown('Met at the market'), 0);
    await tester.pump(AppMotion.slow);
    await tester.pump(AppMotion.medium ~/ 2);
    expect(grown('Met at the market'), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(grown('Met at the market'), 1);

    await reveal(tester, find.text('Ordered the cream'));
    await tester.longPress(find.text('Ordered the cream'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();
    await tester.pump(AppMotion.slow);
    await tester.pump(AppMotion.medium ~/ 2);
    expect(grown('Ordered the cream'), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(find.text('Ordered the cream'), findsNothing);
  });

  testWidgets('long-press deletes an entry once confirmed', (tester) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);

    await reveal(tester, find.text('Ordered the cream'));
    await tester.longPress(find.text('Ordered the cream'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(activities.calls, contains('delete(a1)'));
    expect(find.text('Ordered the cream'), findsNothing);
  });

  testWidgets('a failed delete brings the entry back with a SnackBar', (
    tester,
  ) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);
    activities.failWith = PeopleFailure.network;

    await reveal(tester, find.text('Ordered the cream'));
    await tester.longPress(find.text('Ordered the cream'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Ordered the cream'), findsOneWidget);
    expect(
      find.text("Couldn't save. Check your connection and try again."),
      findsOneWidget,
    );
  });

  testWidgets('a stage entry cannot be deleted', (tester) async {
    activities.recordStage('p1', Stage.customer);
    await openMarie(tester);

    await reveal(tester, find.text('Became a customer'));
    await tester.longPress(find.text('Became a customer'));
    await tester.pumpAndSettle();

    expect(find.text('Delete this entry?'), findsNothing);
  });

  testWidgets('a loyalty entry can be neither edited nor deleted', (
    tester,
  ) async {
    activities.store.add(
      Activity(
        id: 'a1',
        personId: 'p1',
        kind: ActivityKind.loyaltyStart,
        happenedOn: DateTime(2026, 9, 20),
        createdAt: DateTime.utc(2026, 9, 20, 12),
      ),
    );
    await openMarie(tester);

    await reveal(tester, find.text('Started loyalty orders'));
    await tester.tap(find.text('Started loyalty orders'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
    await tester.longPress(find.text('Started loyalty orders'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsNothing);
  });

  testWidgets('tapping an entry edits it', (tester) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);

    await reveal(tester, find.text('Ordered the cream'));
    await tester.tap(find.text('Ordered the cream'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ordered the cream'),
      'Ordered the cream and the soap',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(activities.calls, contains('update(a1)'));
    expect(find.text('Ordered the cream and the soap'), findsOneWidget);
  });

  testWidgets('Delete in the edit sheet confirms, then deletes', (
    tester,
  ) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);

    await reveal(tester, find.text('Ordered the cream'));
    await tester.tap(find.text('Ordered the cream'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(activities.calls, contains('delete(a1)'));
    expect(find.text('Ordered the cream'), findsNothing);
  });

  testWidgets('only the latest stage entry opens', (tester) async {
    Activity stage(String id, Stage stage, int day) => Activity(
      id: id,
      personId: 'p1',
      kind: ActivityKind.stage,
      happenedOn: DateTime(2026, 9, day),
      stage: stage,
      createdAt: DateTime.utc(2026, 9, day, 12),
    );
    activities.store.addAll([
      stage('s1', Stage.customer, 20),
      stage('s2', Stage.prospect, 25),
    ]);
    await openMarie(tester);
    final save = find.widgetWithText(FilledButton, 'Save');

    await reveal(tester, find.text('Became a customer'));
    await tester.tap(find.text('Became a customer'));
    await tester.pumpAndSettle();
    expect(save, findsNothing);

    await reveal(tester, find.text('Back to prospects'));
    await tester.tap(find.text('Back to prospects'));
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
  });

  testWidgets('screen readers hear that a tap edits', (tester) async {
    final semantics = tester.ensureSemantics();
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    activities.recordStage('p1', Stage.customer);
    await openMarie(tester);

    for (final title in ['Ordered the cream', 'Became a customer']) {
      await reveal(tester, find.text(title));
      expect(
        _customActions(tester, find.text(title)),
        contains(
          const CustomSemanticsAction.overridingAction(
            hint: 'Edit',
            action: SemanticsAction.tap,
          ),
        ),
      );
    }
    semantics.dispose();
  });

  testWidgets('screen readers get a Delete action on an entry', (tester) async {
    final semantics = tester.ensureSemantics();
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openMarie(tester);
    await reveal(tester, find.text('Ordered the cream'));

    expect(
      _customActions(tester, find.text('Ordered the cream')),
      contains(const CustomSemanticsAction(label: 'Delete')),
    );
    semantics.dispose();
  });

  testWidgets('Log something from ⋯ adds to the history', (tester) async {
    await openMarie(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to history'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'What happened'),
        matching: find.byType(TextFormField),
      ),
      'Met at the market',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('Met at the market'));
    expect(find.text('Met at the market'), findsOneWidget);
  });

  testWidgets('Log an order from ⋯ reads Order · 100 PV', (tester) async {
    final auth = FakeAuthRepository()
      ..session = true
      ..account = const Account(
        firstName: 'Pauline',
        email: 'p@example.com',
        businessModel: BusinessModel.doterra,
      );
    await openMarie(tester, auth: auth);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to history'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Order'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'Amount'),
        matching: find.byType(TextFormField),
      ),
      '100',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('Order · 100 PV'));
    expect(find.text('Order · 100 PV'), findsOneWidget);
  });

  testWidgets('Add in HISTORY opens Log something', (tester) async {
    await openMarie(tester);

    await reveal(tester, find.text('History'));
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionHeader, 'History'),
        matching: find.text('Add'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Log something with Marie'), findsOneWidget);
  });

  testWidgets('desktop: the split keeps the list and its filter', (
    tester,
  ) async {
    await openContacts(tester, size: _desktop);

    expect(find.text('Pick someone'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Customers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lucas Martin'));
    await tester.pumpAndSettle();

    expect(find.byType(ContactDetails), findsOneWidget);
    expect(find.byType(ContactPage), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    final filter = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Customers'),
    );
    expect(filter.selected, isTrue);
    expect(find.text('Marie Dupont'), findsNothing);
  });

  testWidgets('several picked move to the team together', (tester) async {
    await openContacts(tester);

    await tester.longPress(find.text('Marie Dupont'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lucas Martin'));
    await tester.pumpAndSettle();
    // The picking's actions take the bottom navigation's place.
    expect(find.byType(FloatingNavBar), findsNothing);
    await tester.tap(find.text('Move to…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Team').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Move to team'));
    await tester.pumpAndSettle();

    expect(people.calls, contains('setStage(p2, p1, team)'));
    expect(people.store['p1']!.stage, Stage.team);
    expect(people.store['p2']!.stage, Stage.team);
    expect(find.text('2 selected'), findsNothing);
    expect(find.byType(FloatingNavBar), findsOneWidget);
  });

  testWidgets('back ends the picking and brings the navigation back', (
    tester,
  ) async {
    await openContacts(tester);

    await tester.longPress(find.text('Marie Dupont'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingNavBar), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('1 selected'), findsNothing);
    expect(find.byType(FloatingNavBar), findsOneWidget);
  });

  testWidgets('desktop: deleting the open person empties the pane', (
    tester,
  ) async {
    await openContacts(tester, size: _desktop);
    await tester.tap(find.text('Marie Dupont'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Select'));
    await tester.pump();
    await tester.tap(find.text('Select all'));
    await tester.pump();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(people.calls, contains('delete(p2, p1)'));
    expect(find.text('Pick someone'), findsOneWidget);
    expect(find.byType(ContactDetails), findsNothing);
  });

  testWidgets('desktop: right-click deletes an entry in the split', (
    tester,
  ) async {
    activities.store.add(_note('a1', 'Ordered the cream', 10));
    await openContacts(tester, size: _desktop);
    await tester.tap(find.text('Marie Dupont'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('Ordered the cream'));
    await tester.tap(find.text('Ordered the cream'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(activities.calls, contains('delete(a1)'));
    expect(find.text('Ordered the cream'), findsNothing);
  });

  group('report', () {
    String path() => container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;

    testWidgets('an entry with a report shows its first line and opens it', (
      tester,
    ) async {
      activities.store.add(
        _event('a1', 'Mentoring Marie', 8, eventId: 'ev1', report: _mentoring),
      );
      await openMarie(tester);

      await reveal(tester, find.text('Mentoring Marie'));
      expect(find.text('Her start, her first orders'), findsOneWidget);
      expect(find.byIcon(Icons.description_outlined), findsOneWidget);
      await tester.tap(find.text('Mentoring Marie'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        find.text('Her start, her first orders\nand the workshop'),
        findsOneWidget,
      );
      expect(find.text('To do'), findsOneWidget);
      expect(find.text('Blockers'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);

      await tester.tap(find.text('Open event'));
      await tester.pumpAndSettle();
      expect(path(), Routes.eventLocation('ev1'));
    });

    testWidgets('an event entry without a report, or without an event, '
        'still edits and deletes', (tester) async {
      activities.store.addAll([
        _event('a1', 'Came to the workshop', 8, eventId: 'ev1'),
        _event('a2', 'Old event', 4, report: _mentoring),
      ]);
      await openMarie(tester);

      for (final title in ['Came to the workshop', 'Old event']) {
        await reveal(tester, find.text(title));
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
        Navigator.pop(tester.element(find.text('Save')));
        await tester.pumpAndSettle();
      }
      expect(find.byIcon(Icons.description_outlined), findsNothing);

      await reveal(tester, find.text('Old event'));
      await tester.longPress(find.text('Old event'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this entry?'), findsOneWidget);
    });

    testWidgets('long-press on an entry with a report still deletes', (
      tester,
    ) async {
      activities.store.add(
        _event('a1', 'Mentoring Marie', 8, eventId: 'ev1', report: _mentoring),
      );
      await openMarie(tester);

      await reveal(tester, find.text('Mentoring Marie'));
      await tester.longPress(find.text('Mentoring Marie'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this entry?'), findsOneWidget);
    });

    testWidgets('desktop: the report takes the place of What you know, '
        'swaps, and closes', (tester) async {
      activities.store.addAll([
        _event('a1', 'Mentoring Marie', 8, eventId: 'ev1', report: _mentoring),
        _event(
          'a2',
          'Second call',
          4,
          eventId: 'ev2',
          report: const [
            (label: 'Topics', text: 'Her questions\nabout the kit'),
          ],
        ),
      ]);
      await openContacts(tester, size: _desktop);
      await tester.tap(find.text('Marie Dupont'));
      await tester.pumpAndSettle();
      expect(find.text('Info'), findsOneWidget);

      await tester.tap(find.text('Mentoring Marie'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Info'), findsNothing);
      expect(find.text('Pick her kit'), findsOneWidget);
      // The history stays.
      expect(find.text('Second call'), findsOneWidget);

      await tester.tap(find.text('Second call'));
      await tester.pumpAndSettle();
      expect(find.text('Pick her kit'), findsNothing);
      expect(find.text('Her questions\nabout the kit'), findsOneWidget);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.text('Her questions\nabout the kit'), findsNothing);
      expect(find.text('Info'), findsOneWidget);

      await tester.tap(find.text('Second call'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open event'));
      await tester.pumpAndSettle();
      expect(path(), Routes.eventLocation('ev2'));
    });
  });

  const markFirst = 'Mark "Send a first message" done';
  const couldNotSave = "Couldn't save. Check your connection and try again.";

  testWidgets('ticking a step moves the card on and logs it', (tester) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);

    expect(find.text('Samples workflow · step 1 of 5'), findsOneWidget);
    await tester.tap(find.byTooltip(markFirst));
    await tester.pumpAndSettle();

    expect(find.text('Send the samples'), findsOneWidget);
    expect(find.text('Samples workflow · step 2 of 5'), findsOneWidget);
    expect(people.calls, contains('completeStep(p1, samples-1)'));
  });

  testWidgets('Undo after ticking the next step brings it back (#372)', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);
    await tester.tap(find.byTooltip(markFirst));
    await tester.pumpAndSettle();

    expect(
      find.text('Done for Marie Dupont: Send a first message'),
      findsOneWidget,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(people.calls, contains('undoStep(p1, samples-1)'));
    expect(find.text('Samples workflow · step 1 of 5'), findsOneWidget);
    expect(activities.store, isEmpty);
  });

  testWidgets('Next step lists her tasks, a future one too (#607)', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    tasks.store
      ..['r1'] = _aboutMarie('r1', 'Send her the price list', 5)
      ..['r2'] = Task(
        id: 'r2',
        title: 'Ask Lucas about his order',
        note: null,
        dueOn: today(),
        doneOn: null,
        createdAt: DateTime.utc(2026),
        personId: 'p2',
      );
    await openMarie(tester);

    final task = find.text('Send her the price list');
    await tester.ensureVisible(task);
    expect(task, findsOneWidget);
    expect(find.text('Due in 5 days'), findsOneWidget);
    expect(find.text('Ask Lucas about his order'), findsNothing);
  });

  testWidgets('a ticked task draws its check, then slides out (#384)', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    tasks.store['r1'] = _aboutMarie('r1', 'Call back about the diffuser', 0);
    await openMarie(tester);
    final tick = find.byTooltip('Mark "Call back about the diffuser" done');
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    final task = find.text('Call back about the diffuser').first;
    final x = tester.getTopLeft(task).dx;

    tasks.gate = Completer<void>();
    await tester.tap(tick);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    tasks.gate!.complete();
    tasks.gate = null;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Still there, check drawing: nothing has moved yet.
    expect(tester.getTopLeft(task).dx, x);

    await tester.pump(AppMotion.medium + AppMotion.slow);
    await tester.pump(AppMotion.slow ~/ 2);
    expect(tester.getTopLeft(task).dx, lessThan(x));
    await tester.pumpAndSettle();
    expect(tasks.calls, contains(startsWith('setDone(r1, ')));
    expect(
      find.descendant(
        of: find.byType(NextStepCard),
        matching: find.text('Call back about the diffuser'),
      ),
      findsNothing,
    );
  });

  testWidgets('a task ticked on a contact can be undone after leaving it', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    tasks.store['r1'] = _aboutMarie('r1', 'Call back about the diffuser', 0);
    await openMarie(tester);
    final tick = find.byTooltip('Mark "Call back about the diffuser" done');
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();
    // Back sits in the hero, scrolled away with it.
    await tester.ensureVisible(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ContactPage), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(tasks.calls, contains('setDone(r1, null)'));
    await tester.tap(find.text('Marie Dupont'));
    await tester.pumpAndSettle();
    expect(find.text('Call back about the diffuser'), findsOneWidget);
  });

  testWidgets('Add a task: about her already, then ticked (#607)', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);

    await tester.tap(find.text('Add a task'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(LoomiaDialog),
        matching: find.text('Marie Dupont'),
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'What'),
        matching: find.byType(TextFormField),
      ),
      'Call back about the diffuser',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(
      tasks.calls,
      contains(
        'add(Call back about the diffuser, ${dayColumn(today())}, '
        'person: p1)',
      ),
    );
    expect(find.text('Call back about the diffuser'), findsOneWidget);
    // The step is still there.
    expect(find.text('Send a first message'), findsOneWidget);

    final tick = find.byTooltip('Mark "Call back about the diffuser" done');
    await tester.ensureVisible(tick);
    await tester.pumpAndSettle();
    await tester.tap(tick);
    await tester.pumpAndSettle();

    expect(tasks.calls, contains(startsWith('setDone(')));
    expect(find.text('Send a first message'), findsOneWidget);
  });

  testWidgets('a tick in flight takes no second tap: one step, not two', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);
    people.gate = Completer<void>();

    await tester.tap(find.byTooltip(markFirst));
    await tester.pump();
    await tester.tap(find.byTooltip(markFirst));
    await tester.pump();
    people.gate!.complete();
    people.gate = null;
    await tester.pumpAndSettle();

    expect(
      people.calls.where((call) => call.startsWith('completeStep')),
      hasLength(1),
    );
  });

  testWidgets('Later in flight leaves the ring empty; its tick fills it', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);
    final ring = find.ancestor(
      of: find.byTooltip(markFirst),
      matching: find.byType(TickRing),
    );
    people.gate = Completer<void>();

    await tester.tap(
      find.descendant(
        of: find.byType(NextStepCard),
        matching: find.byTooltip(RegExp('^More for ')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(tester.widget<TickRing>(ring).selected, isFalse);
    expect(tester.widget<TickRing>(ring).onPressed, isNull);
    people.gate!.complete();
    await tester.pumpAndSettle();

    people.gate = Completer<void>();
    await tester.tap(find.byTooltip(markFirst));
    await tester.pump();
    expect(tester.widget<TickRing>(ring).selected, isTrue);
    people.gate!.complete();
    people.gate = null;
    await tester.pumpAndSettle();
  });

  testWidgets('a failed tick says so and keeps the step', (tester) async {
    people.store['p1'] = _marieOn(1);
    await openMarie(tester);
    people.failWith = PeopleFailure.network;

    await tester.tap(find.byTooltip(markFirst));
    await tester.pumpAndSettle();

    expect(find.text(couldNotSave), findsOneWidget);
    expect(find.text('Send a first message'), findsOneWidget);
  });

  testWidgets('Pause from ⋯ shows the paused card; Resume brings it back', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(2);
    await openMarie(tester);

    await tester.tap(pageMore);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause — not now'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Paused since'), findsOneWidget);
    expect(people.store['p1']!.prospectStatus, ProspectStatus.notNow);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Resume'));
    await tester.pumpAndSettle();

    expect(find.text('Send the samples'), findsOneWidget);
  });

  testWidgets('done: Became a customer opens the move to customers', (
    tester,
  ) async {
    people.store['p1'] = _marieOn(6);
    await openMarie(tester);

    await reveal(
      tester,
      find.widgetWithText(FilledButton, 'Became a customer'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Became a customer'));
    await tester.pumpAndSettle();

    expect(find.text('Marie is now a customer'), findsOneWidget);
  });

  testWidgets('Change workflow from ⋯ opens the sheet', (tester) async {
    people.store['p1'] = _marieOn(2);
    await openMarie(tester);

    await tester.tap(pageMore);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change workflow'));
    await tester.pumpAndSettle();

    expect(find.text("Change Marie's workflow"), findsOneWidget);
  });

  testWidgets('workflows loading: a spinner in the card, the page works', (
    tester,
  ) async {
    final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples())
      ..gate = Completer<void>();
    people.store['p1'] = _marieOn(1);
    // Today spins too while the workflows load: nothing settles, pump by hand.
    final container = await pumpLoomia(
      tester,
      size: _phone,
      people: people,
      activities: activities,
      workflows: workflows,
      settle: false,
    );
    container.read(routerProvider).go(Routes.contactLocation('p1'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.descendant(
        of: find.byType(NextStepSection),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(find.text('Marie Dupont'), findsWidgets);
    workflows.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('Send a first message'), findsOneWidget);
  });

  testWidgets('workflows failed: the card says so, Try again loads them', (
    tester,
  ) async {
    final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples())
      ..failWith = PeopleFailure.network;
    people.store['p1'] = _marieOn(1);
    await openMarie(tester, workflows: workflows);

    expect(find.text("You're offline."), findsOneWidget);
    workflows.failWith = null;
    await tester.tap(
      find.descendant(
        of: find.byType(NextStepSection),
        matching: find.text('Try again'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Send a first message'), findsOneWidget);
  });

  testWidgets('dates: added, edited and deleted from the sheet', (
    tester,
  ) async {
    await openMarie(tester);

    Future<void> tapShown(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapShown(
      find.descendant(
        of: find.widgetWithText(SectionHeader, 'Dates'),
        matching: find.text('Add'),
      ),
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(people.calls, contains('addDate(p1)'));
    final added = people.store['p1']!.dates.single;
    expect(added.kind, DateKind.birthday);
    expect(added.remindAhead, 3);

    await tapShown(find.text('Birthday'));
    expect(find.text('Edit the date'), findsOneWidget);
    await tester.tap(find.text('No reminder'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(people.calls, contains('updateDate(${added.id})'));
    expect(people.store['p1']!.dates.single.remindAhead, isNull);

    await tapShown(find.text('Birthday'));
    await tester.tap(find.byTooltip('Delete date'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(people.calls, contains('deleteDate(${added.id})'));
    expect(people.store['p1']!.dates, isEmpty);
    expect(find.text('Birthday'), findsNothing);
  });
}
