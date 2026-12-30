import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/loomia_progress_bar.dart';
import 'package:loomia/core/ui/loomia_top_bar.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/presentation/event_page.dart';
import 'package:loomia/features/contacts/domain/activity.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/contact_page.dart';
import 'package:loomia/features/goals/domain/month_plan.dart';
import 'package:loomia/features/goals/presentation/goal_line.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_sheet.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/today/presentation/today_hero.dart';
import 'package:loomia/features/today/presentation/today_page.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_harness.dart';
import '../calendar/fake_event_repository.dart';
import '../contacts/fake_activity_repository.dart';
import '../contacts/fake_people_repository.dart';
import '../goals/fake_goals_repository.dart';
import '../messages/fake_message_template_repository.dart';
import '../tasks/fake_task_repository.dart';
import '../workflows/fake_workflow_repository.dart';

const _phone = Size(390, 844);
// Tall enough that every row is built without scrolling; the cap follows the
// width alone.
const _tallPhone = Size(390, 1800);
const _tallDesktop = Size(1440, 1800);

const _markFirst = 'Mark "Send a first message" done';

/// On Samples at [at], last ticked [ago] days before today. Samples' steps
/// are due 0, 1, 4, 3 and 7 days after the last tick.
Person _on(
  String id,
  String name, {
  num at = 1,
  int ago = 0,
  DateTime? pausedAt,
}) => Person(
  id: id,
  name: name,
  stage: Stage.prospect,
  stageSince: DateTime.utc(2026, 3, 4),
  place: (
    workflowId: 'samples',
    atPosition: at,
    lastTick: addDays(today(), -ago),
  ),
  pausedAt: pausedAt,
);

/// A task about [personId], due [inDays] from today: negative is late.
Task _about(String personId, String text, int inDays, {Repeat? repeat}) => Task(
  id: 'r-$text',
  title: text,
  note: null,
  dueOn: addDays(today(), inDays),
  doneOn: null,
  createdAt: DateTime.utc(2026),
  repeat: repeat,
  personId: personId,
);

const _markPriceList = 'Mark "Send her the price list" done';

/// A history entry on [on] (today by default), as a tick writes it.
Activity _done(
  String id, {
  ActivityKind kind = ActivityKind.step,
  DateTime? on,
}) => Activity(
  id: id,
  personId: 'p9',
  kind: kind,
  happenedOn: on ?? today(),
  text: 'Entry $id',
  createdAt: DateTime.utc(2026),
);

/// Samples with [templateId] on its first step.
Future<FakeWorkflowRepository> _samplesWithTemplate(String templateId) async {
  final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples());
  final step = workflows.store.firstWhere((w) => w.id == 'samples').steps.first;
  await workflows.updateStep(
    step.id,
    label: step.label,
    days: step.days,
    loyaltySetup: false,
    messageTemplateId: templateId,
  );
  return workflows;
}

/// Picks [label] in the only card's ⋯ menu.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(RegExp('^More for ')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// The only card's ring.
TickRing _ring(WidgetTester tester) =>
    tester.widget<TickRing>(find.byType(TickRing));

const _offer = MessageTemplate(
  id: 'offer',
  name: 'Samples offer',
  body: 'Hi {first_name}!',
);

void main() {
  testWidgets('a step with a template shows Message; it opens the sheet', (
    tester,
  ) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(
      tester,
      size: _phone,
      people: people,
      workflows: await _samplesWithTemplate('offer'),
      messageTemplates: FakeMessageTemplateRepository(const [_offer]),
    );

    // At a month's end the plan card comes first: the button can sit under
    // the bar.
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Message'));
    await tester.pumpAndSettle();

    expect(find.text('Message to Anna'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byType(MessageForm),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      'Hi Anna!',
    );
    expect(
      find.text('Nothing is ticked: the step stays to do.'),
      findsOneWidget,
    );
  });

  testWidgets('a step with a template is still ticked by Mark as done', (
    tester,
  ) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(
      tester,
      size: _phone,
      people: people,
      workflows: await _samplesWithTemplate('offer'),
      messageTemplates: FakeMessageTemplateRepository(const [_offer]),
    );

    await tester.tap(find.byTooltip(_markFirst));
    await tester.pumpAndSettle();

    expect(people.calls, contains('completeStep(p1, samples-1)'));
  });

  testWidgets('no template, or a deleted one: no Message', (tester) async {
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([_on('p1', 'Anna')]),
      workflows: await _samplesWithTemplate('gone'),
      messageTemplates: FakeMessageTemplateRepository(const [_offer]),
    );

    expect(find.widgetWithText(FilledButton, 'Message'), findsNothing);
    expect(find.byTooltip(_markFirst), findsOneWidget);
  });

  testWidgets('due today and late show, oldest first; not yet due and '
      'paused do not', (tester) async {
    final people = FakePeopleRepository([
      _on('p1', 'Anna'),
      _on('p2', 'Bruno', ago: 2),
      _on('p3', 'Chloé', at: 2),
      _on('p4', 'Dora', pausedAt: DateTime.utc(2026, 9)),
    ]);
    await pumpLoomia(tester, size: _phone, people: people);

    expect(find.text('2 people to follow up today'), findsOneWidget);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('Chloé'), findsNothing);
    expect(find.text('Dora'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Bruno')).dy,
      lessThan(tester.getTopLeft(find.text('Anna')).dy),
    );
    expect(find.text('Send a first message'), findsNWidgets(2));
    expect(find.text('Samples workflow · step 1 of 5'), findsNWidgets(2));
    // The accent chip only where the date says something: late.
    expect(find.text('2 days late'), findsOneWidget);
    expect(find.text('Due today'), findsNothing);
    // Who each person is: a badge on the avatar, no chip (#671).
    expect(find.text('Prospect'), findsNothing);
    expect(find.byType(SproutIcon), findsNWidgets(2));
  });

  testWidgets('today hero sits on the gradient on a phone', (tester) async {
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([_on('p1', 'Anna')]),
    );

    expect(
      find.ancestor(
        of: find.byType(TodayHero),
        matching: find.byType(HeroPanel),
      ),
      findsOneWidget,
    );
  });

  testWidgets('scrolled on a phone, the hero keeps Today and its progress', (
    tester,
  ) async {
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([
        for (var i = 0; i < 8; i++) _on('p$i', 'Person $i', ago: i % 2),
      ]),
    );
    Finder inHero(Finder finder) =>
        find.descendant(of: find.byType(HeroPanel), matching: finder);
    final total = find.textContaining(RegExp(r'^0 of \d+ done$'));
    expect(inHero(find.byType(TodayHero)), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(inHero(find.byType(TodayHero)), findsNothing);
    expect(inHero(find.byType(LoomiaTopBar)), findsNothing);
    expect(inHero(find.text('Today')), findsOneWidget);
    expect(inHero(find.byType(LoomiaProgressBar)), findsOneWidget);
    expect(inHero(total), findsOneWidget);
    expect(tester.getTopLeft(find.byType(HeroPanel)).dy, 0);
  });

  testWidgets('all done, scrolled on a phone: the full bar stays', (
    tester,
  ) async {
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([
        // On the team for a year, quiet for two months: Catch up rows, so
        // the list scrolls with nothing due.
        for (var i = 0; i < 8; i++)
          Person(
            id: 'q$i',
            name: 'Quiet $i',
            stage: Stage.team,
            stageSince: addDays(today(), -365).toUtc(),
            createdAt: addDays(today(), -365).toUtc(),
            lastContactOn: addDays(today(), -60),
          ),
      ]),
      activities: FakeActivityRepository([_done('a'), _done('b'), _done('c')]),
    );
    Finder inHero(Finder finder) =>
        find.descendant(of: find.byType(HeroPanel), matching: finder);
    expect(find.text("You're all done for today"), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.text("You're all done for today"), findsNothing);
    expect(inHero(find.byType(LoomiaProgressBar)), findsOneWidget);
    expect(inHero(find.text('3 of 3 done')), findsOneWidget);
  });

  testWidgets('a tick sends completeStep and the row leaves', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(tester, size: _phone, people: people);

    await tester.tap(find.byTooltip(_markFirst));
    await tester.pumpAndSettle();

    expect(people.calls, contains('completeStep(p1, samples-1)'));
    // The next step is due tomorrow: nothing left, the hero stays, full.
    expect(find.text('Anna'), findsNothing);
    expect(find.text("You're all done for today"), findsOneWidget);
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(find.text('You are up to date'), findsNothing);
  });

  testWidgets('the hero counts what was already done today, anywhere', (
    tester,
  ) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    final activities = FakeActivityRepository([
      _done('step'),
      _done('reminder', kind: ActivityKind.reminder),
      // Logged, or yesterday's: not today's list.
      _done('call', kind: ActivityKind.call),
      _done('old', on: addDays(today(), -1)),
    ]);
    await pumpLoomia(
      tester,
      size: _phone,
      people: people,
      activities: activities,
    );

    expect(find.text('2 of 3 done'), findsOneWidget);
  });

  testWidgets('a tick moves the bar', (tester) async {
    final people = FakePeopleRepository([
      _on('p1', 'Anna'),
      _on('p2', 'Bruno', ago: 2),
    ]);
    // Tall: from the 28th a Plan-next-month card pushes Anna's row under
    // the nav bar on a real phone height.
    await pumpLoomia(tester, size: _tallPhone, people: people);
    expect(find.text('0 of 2 done'), findsOneWidget);

    await tester.tap(find.byTooltip(_markFirst).last);
    await tester.pumpAndSettle();

    expect(find.text('1 of 2 done'), findsOneWidget);
  });

  testWidgets('pull to refresh counts again', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    final activities = FakeActivityRepository();
    await pumpLoomia(
      tester,
      size: _phone,
      people: people,
      activities: activities,
    );
    expect(find.text('0 of 1 done'), findsOneWidget);
    // Ticked on another device meanwhile.
    activities.store.add(_done('elsewhere'));

    await tester.fling(find.text('Anna'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('1 of 2 done'), findsOneWidget);
  });

  testWidgets('a ticked row slides out while the others stay', (tester) async {
    final people = FakePeopleRepository([
      _on('p1', 'Anna'),
      _on('p2', 'Bruno', ago: 2),
    ]);
    // Tall: from the 28th a Plan-next-month card pushes Anna's row under
    // the nav bar on a real phone height.
    await pumpLoomia(tester, size: _tallPhone, people: people);
    final left = tester.getTopLeft(find.text('Anna')).dx;

    await tester.tap(find.byTooltip(_markFirst).last);
    await tester.pump();
    // First its check is drawn and held (#384).
    await tester.pump(AppMotion.medium + AppMotion.slow ~/ 2);
    expect(tester.getTopLeft(find.text('Anna')).dx, left);
    await tester.pump(AppMotion.slow ~/ 2);
    await tester.pump(const Duration(milliseconds: 120));

    expect(tester.getTopLeft(find.text('Anna')).dx, lessThan(left));
    expect(tester.getTopLeft(find.text('Bruno')).dx, left);
    await tester.pumpAndSettle();
    expect(find.text('Anna'), findsNothing);
    expect(find.text('Bruno'), findsOneWidget);
  });

  testWidgets('a tick in flight takes no second tap: one step, not two', (
    tester,
  ) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(tester, size: _phone, people: people);
    people.gate = Completer<void>();

    await tester.tap(find.byTooltip(_markFirst));
    await tester.pump();
    // The ring's own tick: it fills.
    expect(_ring(tester).selected, isTrue);
    await tester.tap(find.byTooltip(_markFirst));
    await tester.pump();
    people.gate!.complete();
    people.gate = null;
    await tester.pumpAndSettle();

    expect(
      people.calls.where((call) => call.startsWith('completeStep')),
      hasLength(1),
    );
  });

  testWidgets('a failed tick says so and keeps the row', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(tester, size: _phone, people: people);
    people.failWith = PeopleFailure.network;

    await tester.tap(find.byTooltip(_markFirst));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't save. Check your connection and try again."),
      findsOneWidget,
    );
    expect(find.text('Anna'), findsOneWidget);
    expect(find.byTooltip(_markFirst), findsOneWidget);
    expect(find.text('0 of 1 done'), findsOneWidget);
  });

  testWidgets('a repeating task about her says how it repeats (#486)', (
    tester,
  ) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    final tasks = FakeTaskRepository([
      _about(
        'p1',
        'Ask how the oils go',
        0,
        repeat: (
          every: 1,
          unit: RepeatUnit.month,
          from: DateTime(2026, 10, 3),
          until: null,
          scheduledOn: addDays(today(), 0),
        ),
      ),
    ]);
    await pumpLoomia(tester, size: _tallPhone, people: people, tasks: tasks);

    expect(find.text('Every month on the 3rd'), findsOneWidget);
  });

  testWidgets('a task about her joins Priority beside the step; the person '
      'counts once', (tester) async {
    final people = FakePeopleRepository([
      _on('p1', 'Anna'),
      _on('p2', 'Bruno', at: 2),
    ]);
    final tasks = FakeTaskRepository([
      _about('p1', 'Send her the price list', -2),
      _about('p1', 'Next week', 7),
      _about('p2', 'Call back', 0),
    ]);
    await pumpLoomia(tester, size: _tallPhone, people: people, tasks: tasks);

    expect(find.text('2 people to follow up today'), findsOneWidget);
    expect(find.text('Send her the price list'), findsOneWidget);
    expect(find.text('Call back'), findsOneWidget);
    // What she wrote needs no label (#607).
    expect(find.text('Reminder'), findsNothing);
    expect(find.textContaining('Next week'), findsNothing);
    // Late: the accent chip; due today: none.
    expect(find.text('2 days late'), findsOneWidget);
    expect(find.text('Due today'), findsNothing);
    final reminder = tester.getTopLeft(find.text('Send her the price list'));
    final step = tester.getTopLeft(find.text('Send a first message'));
    expect(reminder.dy, lessThan(step.dy));
  });

  testWidgets('ticking a task about her leaves the step tickable, and it '
      'goes', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    final tasks = FakeTaskRepository([
      _about('p1', 'Send her the price list', -2),
    ]);
    await pumpLoomia(tester, size: _phone, people: people, tasks: tasks);
    tasks.gate = Completer<void>();

    await tester.tap(find.byTooltip(_markPriceList));
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip(_markFirst),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
    tasks.gate!.complete();
    tasks.gate = null;
    await tester.pumpAndSettle();

    expect(
      tasks.calls,
      contains(
        'setDone(r-Send her the price list, ${today().toIso8601String().substring(0, 10)})',
      ),
    );
    expect(find.text('Send her the price list'), findsNothing);
    expect(find.byTooltip(_markFirst), findsOneWidget);
  });

  testWidgets('five rows on a phone; And N more waiting shows the rest', (
    tester,
  ) async {
    final people = FakePeopleRepository([
      for (var i = 1; i <= 7; i++) _on('p$i', 'Person $i'),
    ]);
    await pumpLoomia(tester, size: _tallPhone, people: people);

    expect(find.byType(ActionItem), findsNWidgets(5));
    expect(find.text('7 people to follow up today'), findsOneWidget);
    await tester.tap(find.text('And 2 more waiting'));
    await tester.pumpAndSettle();

    expect(find.byType(ActionItem), findsNWidgets(7));
    expect(find.textContaining('more waiting'), findsNothing);
  });

  testWidgets('six rows on a desktop', (tester) async {
    final people = FakePeopleRepository([
      for (var i = 1; i <= 7; i++) _on('p$i', 'Person $i'),
    ]);
    await pumpLoomia(tester, size: _tallDesktop, people: people);

    expect(find.byType(ActionItem), findsNWidgets(6));
    expect(find.text('And one more waiting'), findsOneWidget);
  });

  testWidgets('a spinner while loading, then the rows', (tester) async {
    final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples())
      ..gate = Completer<void>();
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([_on('p1', 'Anna')]),
      workflows: workflows,
      settle: false,
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    workflows.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('Anna'), findsOneWidget);
  });

  testWidgets('a failed load says so; Try again loads Today', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')])
      ..failWith = PeopleFailure.network;
    await pumpLoomia(tester, size: _phone, people: people);

    expect(find.text("You're offline"), findsOneWidget);
    people.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Anna'), findsOneWidget);
  });

  testWidgets('a failed load that is not the connection does not blame it', (
    tester,
  ) async {
    final people = FakePeopleRepository()..failWith = PeopleFailure.unknown;
    await pumpLoomia(tester, size: _phone, people: people);

    expect(find.text("Couldn't load today."), findsOneWidget);
    expect(
      find.text('Something went wrong on our side. Try again in a moment.'),
      findsOneWidget,
    );
    expect(find.text("You're offline"), findsNothing);
  });

  testWidgets('nobody due: up to date', (tester) async {
    await pumpLoomia(tester, size: _phone, people: FakePeopleRepository());

    expect(find.text('You are up to date'), findsOneWidget);
  });

  testWidgets('a failed refresh keeps the rows', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')]);
    await pumpLoomia(tester, size: _phone, people: people);
    people.failWith = PeopleFailure.network;

    await tester.fling(find.text('Anna'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Anna'), findsOneWidget);
    expect(
      find.text("Couldn't refresh. You're seeing the last loaded list."),
      findsOneWidget,
    );
    expect(find.text("You're offline"), findsNothing);
  });

  group('a step row opens Edit task (#607)', () {
    Future<FakePeopleRepository> open(WidgetTester tester) async {
      final people = FakePeopleRepository([_on('p1', 'Anna')]);
      await pumpLoomia(tester, size: _phone, people: people);
      await tester.tap(find.text('Anna'));
      await tester.pumpAndSettle();
      expect(find.text('Edit task'), findsOneWidget);
      expect(find.text('Samples workflow · step 1 of 5'), findsNWidgets(2));
      return people;
    }

    testWidgets('renamed: the new title on Today, nothing put off', (
      tester,
    ) async {
      final people = await open(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Send a first message'),
        'Say hi to Anna',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(people.calls, contains('renameStep(p1:Say hi to Anna)'));
      expect(people.calls.where((c) => c.startsWith('postponeStep')), isEmpty);
      expect(find.text('Say hi to Anna'), findsOneWidget);
    });

    testWidgets('put off to tomorrow: off Today', (tester) async {
      final people = await open(tester);

      await tester.tap(find.text('Tomorrow'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        people.calls.where((c) => c.startsWith('postponeStep(p1:')),
        hasLength(1),
      );
      expect(people.calls.where((c) => c.startsWith('renameStep')), isEmpty);
      expect(find.text('Anna'), findsNothing);
    });

    testWidgets('skipped: skipStep', (tester) async {
      final people = await open(tester);

      await tester.tap(find.text('Skip this step'));
      await tester.pumpAndSettle();
      expect(find.text('Skip this step for Anna?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Skip'));
      await tester.pumpAndSettle();

      expect(
        people.calls.where((c) => c.startsWith('skipStep(p1:')),
        hasLength(1),
      );
    });

    testWidgets("Open Anna's page opens the person", (tester) async {
      await open(tester);

      await tester.tap(find.text("Open Anna's page"));
      await tester.pumpAndSettle();

      expect(find.byType(ContactPage), findsOneWidget);
    });
  });

  testWidgets('desktop refresh button reloads the book', (tester) async {
    final people = FakePeopleRepository([_on('p1', 'Anna')])
      ..failWith = PeopleFailure.network;
    await pumpLoomia(tester, size: _tallDesktop, people: people);

    expect(find.text("You're offline"), findsOneWidget);
    people.failWith = null;
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.byTooltip(l10n.contactsRefresh));
    await tester.pumpAndSettle();

    expect(find.text('Anna'), findsOneWidget);
  });

  test('the greeting follows the clock, with the first name if there is '
      'one', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    String at(int hour, int minute, [String name = 'Pauline']) =>
        greeting(l10n, DateTime(2026, 9, 29, hour, minute), name);

    expect(at(0, 0), 'Good morning, Pauline');
    expect(at(11, 59), 'Good morning, Pauline');
    expect(at(12, 0), 'Good afternoon, Pauline');
    expect(at(17, 59), 'Good afternoon, Pauline');
    expect(at(18, 0), 'Good evening, Pauline');
    expect(at(9, 0, ''), 'Good morning');
    expect(at(9, 0, '  '), 'Good morning');
  });

  testWidgets('pull to refresh also brings back a failed goals load', (
    tester,
  ) async {
    final now = today();
    final goals = FakeGoalsRepository(
      plans: [
        MonthPlan(month: DateTime(now.year, now.month), ownVolumeTarget: 2800),
      ],
    )..failWith = PeopleFailure.network;
    await pumpLoomia(
      tester,
      size: _phone,
      people: FakePeopleRepository([_on('p1', 'Anna')]),
      goals: goals,
    );
    expect(find.byType(GoalLine), findsNothing);

    goals.failWith = null;
    // A phone's Today: under its collapsing hero (#649).
    await tester.fling(
      find.byType(CustomScrollView).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.byType(GoalLine), findsOneWidget);
  });

  testWidgets('a new team member is worth a catch-up; logging clears it', (
    tester,
  ) async {
    final activities = FakeActivityRepository();
    final people = FakePeopleRepository([
      Person(
        id: 'bea',
        name: 'Bea Martin',
        stage: Stage.team,
        stageSince: addDays(today(), -9).toUtc(),
        // A prospect first: she joined the team inside Loomia.
        createdAt: addDays(today(), -20).toUtc(),
      ),
    ])..activities = activities;
    await pumpLoomia(
      tester,
      size: _tallPhone,
      people: people,
      activities: activities,
    );
    // Nothing else is due: the section is open.
    expect(find.text('Catch up'), findsOneWidget);

    await tester.tap(find.byTooltip('Add to history'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Welcome call');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Catch up'), findsNothing);
  });

  group('Not now on Catch up', () {
    /// On the team for a year, quiet for two months.
    Person quiet(String id, String name) => Person(
      id: id,
      name: name,
      stage: Stage.team,
      stageSince: addDays(today(), -365).toUtc(),
      createdAt: addDays(today(), -365).toUtc(),
      lastContactOn: addDays(today(), -60),
    );

    testWidgets('a row: out for a month, Undo brings it back', (tester) async {
      final people = FakePeopleRepository([quiet('bea', 'Bea Martin')]);
      await pumpLoomia(tester, size: _tallPhone, people: people);

      await _choose(tester, 'Not now');
      expect(people.calls, contains('dismissCatchUp(bea, ${today()})'));
      expect(find.text('Catch up'), findsNothing);
      expect(
        find.text('Bea Martin is back in Catch up in a month'),
        findsOneWidget,
      );

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(people.calls, contains('dismissCatchUp(bea, null)'));
      expect(find.text('Catch up'), findsOneWidget);
    });

    testWidgets('the folded line puts off everyone in it', (tester) async {
      final people = FakePeopleRepository([
        quiet('bea', 'Bea Martin'),
        quiet('cyr', 'Cyril Roux'),
      ]);
      await pumpLoomia(tester, size: _tallPhone, people: people);
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(people.calls, contains('dismissCatchUp(bea, cyr, ${today()})'));
      expect(find.text('Catch up'), findsNothing);
      expect(
        find.text('2 people are back in Catch up in a month'),
        findsOneWidget,
      );
    });

    testWidgets('a swipe puts the row off; a failure brings it back', (
      tester,
    ) async {
      final people = FakePeopleRepository([quiet('bea', 'Bea Martin')]);
      await pumpLoomia(tester, size: _tallPhone, people: people);

      people.failWith = PeopleFailure.network;
      await tester.drag(find.text('Bea Martin'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Bea Martin'), findsOneWidget);

      people.failWith = null;
      await tester.drag(find.text('Bea Martin'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Catch up'), findsNothing);
    });
  });

  testWidgets('Mark who was there with people loading opens event page', (
    tester,
  ) async {
    final people = FakePeopleRepository()..failWith = PeopleFailure.network;
    final events = FakeEventRepository([
      CalendarEvent(
        id: 'workshop',
        title: 'Workshop',
        startsAt: addDays(today(), -1).add(const Duration(hours: 19)),
        attendees: const [Attendee(personId: 'p1', came: false)],
        eventWorkflowId: 'workshop',
      ),
    ]);
    await pumpLoomia(tester, size: _tallPhone, people: people, events: events);

    expect(find.text('How did Workshop go?'), findsOneWidget);
    await tester.tap(find.text('Mark who was there'));
    await tester.pumpAndSettle();

    // Opens the event page, not the sheet.
    expect(find.byType(EventPage), findsOneWidget);
  });

  testWidgets('What\'s next: the row opens the sheet; answering makes it '
      'leave', (tester) async {
    final samples = FakeWorkflowRepository.samples();
    final flows = [
      Workflow(
        id: 'samples',
        stage: Stage.prospect,
        name: 'Samples',
        isDefault: true,
        steps: samples.first.steps,
        next: const ['health'],
      ),
      ...samples.skip(1),
    ];
    final workflows = FakeWorkflowRepository(flows);
    final people = FakePeopleRepository([
      Person(
        id: 'p1',
        name: 'Sophie Bernard',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026, 9),
        place: (workflowId: 'samples', atPosition: 1e9, lastTick: today()),
      ),
    ])..workflows = workflows.store;
    await pumpLoomia(
      tester,
      size: _tallPhone,
      people: people,
      workflows: workflows,
    );
    expect(find.text('Samples is done'), findsOneWidget);

    await tester.tap(find.text("What's next for Sophie?"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(people.calls, contains('setPlace(p1, health)'));
    expect(find.text('Samples is done'), findsNothing);
  });

  testWidgets("What's next: Later puts it off and the row leaves", (
    tester,
  ) async {
    final samples = FakeWorkflowRepository.samples();
    final workflows = FakeWorkflowRepository([
      Workflow(
        id: 'samples',
        stage: Stage.prospect,
        name: 'Samples',
        isDefault: true,
        steps: samples.first.steps,
        next: const ['health'],
      ),
      ...samples.skip(1),
    ]);
    final people = FakePeopleRepository([
      Person(
        id: 'p1',
        name: 'Sophie Bernard',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026, 9),
        place: (workflowId: 'samples', atPosition: 1e9, lastTick: today()),
      ),
    ])..workflows = workflows.store;
    await pumpLoomia(
      tester,
      size: _tallPhone,
      people: people,
      workflows: workflows,
    );

    await _choose(tester, 'Later');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      people.calls.where((c) => c.startsWith('setLater(p1:next:')),
      hasLength(1),
    );
    expect(find.text('Samples is done'), findsNothing);
  });

  testWidgets('an LRP renewal: Later puts it off and the row leaves', (
    tester,
  ) async {
    final day = [
      for (var ahead = 0; ahead <= 3; ahead++) addDays(today(), ahead).day,
    ].firstWhere((day) => day <= 28);
    final people = FakePeopleRepository([
      Person(
        id: 'p1',
        name: 'Julie Martin',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 9),
        loyaltySince: DateTime(2026, 1, day),
        loyaltyDay: day,
      ),
    ]);
    await pumpLoomia(tester, size: _tallPhone, people: people);
    final row = find.textContaining("Julie's Loyalty orders renews");
    expect(row, findsOneWidget);

    await _choose(tester, 'Later');
    // No later than the renewal: further would skip next month's too.
    final last = tester
        .widget<DatePickerDialog>(find.byType(DatePickerDialog))
        .lastDate;
    expect(last.difference(today()).inDays, lessThanOrEqualTo(3));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      people.calls.where((c) => c.startsWith('setLater(p1:loyalty:')),
      hasLength(1),
    );
    expect(row, findsNothing);
  });

  testWidgets('an LRP renewal: ticking checks it in, and the row leaves', (
    tester,
  ) async {
    // Within the 3 days ahead there is always a day from 1 to 28.
    final day = [
      for (var ahead = 0; ahead <= 3; ahead++) addDays(today(), ahead).day,
    ].firstWhere((day) => day <= 28);
    final activities = FakeActivityRepository();
    final people = FakePeopleRepository([
      Person(
        id: 'p1',
        name: 'Julie Martin',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 9),
        loyaltySince: DateTime(2026, 1, day),
        loyaltyDay: day,
      ),
    ])..activities = activities;
    await pumpLoomia(
      tester,
      size: _tallPhone,
      people: people,
      activities: activities,
    );
    final row = find.textContaining("Julie's Loyalty orders renews");
    expect(row, findsOneWidget);

    await tester.tap(find.byTooltip(RegExp('renews')));
    await tester.pumpAndSettle();

    expect(
      people.calls.where((c) => c.startsWith('checkLoyalty(p1:')),
      hasLength(1),
    );
    expect(row, findsNothing);
  });

  group("a contact's date (#670)", () {
    // Turns 41 in 2 or 3 days, reminded 3 days ahead; never on 29 February,
    // which a non-leap year moves to the 28th.
    final ahead = [2, 3].firstWhere((ahead) {
      final day = addDays(today(), ahead);
      return day.month != 2 || day.day != 29;
    });
    final occurrence = addDays(today(), ahead);
    FakePeopleRepository marie() => FakePeopleRepository([
      Person(
        id: 'p1',
        name: 'Marie Dupont',
        stage: Stage.customer,
        stageSince: DateTime.utc(2026, 9),
        dates: [
          PersonDate(
            id: 'd1',
            kind: DateKind.birthday,
            month: occurrence.month,
            day: occurrence.day,
            year: occurrence.year - 41,
            remindAhead: 3,
            updatedAt: '2026-12-01T00:00:00Z',
          ),
        ],
      ),
    ]);
    final chip = find.text('Birthday in $ahead days · turns 41');

    test(
      'Mark as done writes the day itself, which reads true later',
      () async {
        await initializeDateFormatting('en');
        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(
          dateReminderText(
            l10n,
            Person(
              id: 'p1',
              name: 'Marie Dupont',
              stage: Stage.customer,
              stageSince: DateTime.utc(2026, 9),
            ),
            const PersonDate(
              id: 'd1',
              kind: DateKind.birthday,
              month: 3,
              day: 12,
              year: 1986,
              remindAhead: 3,
              updatedAt: '',
            ),
            DateTime(2027, 3, 12),
          ),
          'Marie: Birthday · March 12 · turns 41',
        );
      },
    );

    testWidgets('its chip counts the days and the age; Message opens the '
        'sheet', (tester) async {
      await pumpLoomia(tester, size: _tallPhone, people: marie());
      expect(chip, findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Message'));
      await tester.pumpAndSettle();

      expect(find.text('Message to Marie'), findsOneWidget);
    });

    testWidgets('Mark as done checks this occurrence, with Undo', (
      tester,
    ) async {
      final people = marie();
      await pumpLoomia(tester, size: _tallPhone, people: people);

      await tester.tap(find.byTooltip('Mark as done'));
      await tester.pumpAndSettle();

      expect(people.store['p1']!.dates.single.checkedFor, occurrence);
      expect(chip, findsNothing);
      expect(find.text('Done for Marie Dupont'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(people.calls, contains('undoDateCheck(d1)'));
      expect(people.store['p1']!.dates.single.checkedFor, isNull);
      expect(chip, findsOneWidget);
    });

    testWidgets('Mark as done takes the card off Today, no reload (#677)', (
      tester,
    ) async {
      final people = marie();
      await pumpLoomia(tester, size: _tallPhone, people: people);
      final loads = people.calls.where((c) => c == 'list()').length;

      await tester.tap(find.byTooltip('Mark as done'));
      await tester.pumpAndSettle();

      expect(people.calls.where((c) => c == 'list()'), hasLength(loads));
      expect(chip, findsNothing);
    });

    testWidgets('Later puts it off, no later than the date', (tester) async {
      final people = marie();
      await pumpLoomia(tester, size: _tallPhone, people: people);

      await _choose(tester, 'Later');
      final last = tester
          .widget<DatePickerDialog>(find.byType(DatePickerDialog))
          .lastDate;
      expect(last, occurrence);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(people.calls, contains('laterDate(d1)'));
      expect(chip, findsNothing);
    });
  });

  group('an event step', () {
    final flow = Workflow(
      id: 'flow',
      stage: Stage.customer,
      name: 'New customer',
      isDefault: true,
      steps: const [
        WorkflowStep(
          id: 'book',
          position: 1,
          label: 'Book the unboxing call',
          days: 0,
          eventWorkflowId: 'workshop',
        ),
      ],
    );
    Person julie() => Person(
      id: 'p1',
      name: 'Julie Martin',
      stage: Stage.customer,
      stageSince: DateTime.utc(2026, 9),
      place: (workflowId: 'flow', atPosition: 1, lastTick: today()),
    );

    testWidgets('the ring beside Plan; Later puts it off and the row '
        'leaves', (tester) async {
      final workflows = FakeWorkflowRepository([flow]);
      final people = FakePeopleRepository([julie()])
        ..workflows = workflows.store;
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: people,
        workflows: workflows,
      );
      expect(find.text('Book the unboxing call'), findsOneWidget);
      expect(
        find.byTooltip('Mark "Book the unboxing call" done'),
        findsOneWidget,
      );
      expect(find.text('Plan'), findsOneWidget);

      await _choose(tester, 'Later');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        people.calls.where((c) => c.startsWith('postponeStep(p1:book:')),
        hasLength(1),
      );
      expect(find.text('Book the unboxing call'), findsNothing);
    });

    testWidgets('Later and Plan in flight leave the ring empty', (
      tester,
    ) async {
      final workflows = FakeWorkflowRepository([flow]);
      final people = FakePeopleRepository([julie()])
        ..workflows = workflows.store;
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: people,
        workflows: workflows,
      );

      people.gate = Completer<void>();
      await _choose(tester, 'Later');
      await tester.tap(find.text('OK'));
      await tester.pump();
      expect(_ring(tester).selected, isFalse);
      expect(_ring(tester).onPressed, isNull);
      people.gate!.complete();
      people.gate = null;
      await tester.pumpAndSettle();
    });

    testWidgets('Plan open: the ring stays empty and inert', (tester) async {
      final workflows = FakeWorkflowRepository([flow]);
      final people = FakePeopleRepository([julie()])
        ..workflows = workflows.store;
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: people,
        workflows: workflows,
      );

      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(_ring(tester).selected, isFalse);
      expect(_ring(tester).onPressed, isNull);
    });

    testWidgets('Plan on a group type invites them to the event picked', (
      tester,
    ) async {
      final workflows = FakeWorkflowRepository([flow]);
      final people = FakePeopleRepository([julie()])
        ..workflows = workflows.store;
      final events = FakeEventRepository([
        CalendarEvent(
          id: 'e1',
          title: 'Huiles et sommeil',
          startsAt: DateTime.now().add(const Duration(days: 4)),
          eventWorkflowId: 'workshop',
        ),
      ]);
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: people,
        workflows: workflows,
        events: events,
      );

      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();

      expect(events.calls, contains('invite(e1:p1)'));
    });
  });

  group('following up an invitation', () {
    final marc = Person(
      id: 'p1',
      name: 'Marc Petit',
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 9),
    );
    CalendarEvent workshop() {
      final day = today();
      return CalendarEvent(
        id: 'e1',
        title: 'Huiles et sommeil',
        startsAt: addDays(day, 2).add(const Duration(hours: 19)),
        eventWorkflowId: 'workshop',
        attendees: [
          Attendee(
            personId: 'p1',
            going: false,
            invitedOn: addDays(day, -3),
            followUpOn: day,
          ),
        ],
      );
    }

    Finder row() => find.textContaining('Follow up Marc about Huiles');

    for (final (button, call, tap)
        in <(String, String, Future<void> Function(WidgetTester))>[
          ('Going', 'setGoing(e1:p1)', (t) => t.tap(find.text('Going'))),
          // The ring.
          (
            'Followed up',
            'followedUp(e1:p1)',
            (t) => t.tap(find.byTooltip('Followed up')),
          ),
          ('Remove', 'uninvite(e1:p1)', (t) => _choose(t, 'Remove')),
        ]) {
      testWidgets('$button writes once and the row leaves', (tester) async {
        final events = FakeEventRepository([workshop()]);
        await pumpLoomia(
          tester,
          size: _tallPhone,
          people: FakePeopleRepository([marc]),
          events: events,
        );
        expect(row(), findsOneWidget);
        expect(find.text('One person to follow up today'), findsOneWidget);

        await tap(tester);
        await tester.pumpAndSettle();

        expect(events.calls.where((c) => c == call), hasLength(1));
        expect(row(), findsNothing);
      });
    }

    for (final (button, fills, tap)
        in <(String, bool, Future<void> Function(WidgetTester))>[
          ('Going', false, (t) => t.tap(find.text('Going'))),
          ('Remove', false, (t) => _choose(t, 'Remove')),
          ('Followed up', true, (t) => t.tap(find.byTooltip('Followed up'))),
        ]) {
      testWidgets('$button in flight: the ring ${fills ? '' : 'never '}fills', (
        tester,
      ) async {
        final events = FakeEventRepository([workshop()]);
        await pumpLoomia(
          tester,
          size: _tallPhone,
          people: FakePeopleRepository([marc]),
          events: events,
        );
        events.gate = Completer<void>();

        await tap(tester);
        await tester.pump();

        expect(_ring(tester).selected, fills);
        expect(_ring(tester).onPressed, isNull);
        events.gate!.complete();
        events.gate = null;
        await tester.pumpAndSettle();
      });
    }

    testWidgets('Later puts it off and the row leaves', (tester) async {
      final events = FakeEventRepository([workshop()]);
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: FakePeopleRepository([marc]),
        events: events,
      );

      await _choose(tester, 'Later');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(
        events.calls.where((c) => c.startsWith('followUpLater(e1:p1:')),
        hasLength(1),
      );
      expect(row(), findsNothing);
    });

    testWidgets('a failure says so and keeps the row', (tester) async {
      final events = FakeEventRepository([workshop()]);
      await pumpLoomia(
        tester,
        size: _tallPhone,
        people: FakePeopleRepository([marc]),
        events: events,
      );
      events.failWith = PeopleFailure.network;

      await tester.tap(find.text('Going'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(row(), findsOneWidget);
    });
  });
}
