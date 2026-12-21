import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/next_step_section.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../../workflows/fake_workflow_repository.dart';

final _today = DateTime(2026, 9, 29);
final _samples = FakeWorkflowRepository.samples().first;
final _newCustomer = FakeWorkflowRepository.samples()[2];

Person _sarah({Stage stage = Stage.prospect}) => Person(
  id: 'p1',
  name: 'Sarah Martin',
  stage: stage,
  stageSince: DateTime.utc(2026, 3, 4),
);

Task _about(String id, String title, DateTime dueOn, {Repeat? repeat}) => Task(
  id: id,
  title: title,
  note: null,
  dueOn: dueOn,
  doneOn: null,
  createdAt: DateTime.utc(2026, 9),
  repeat: repeat,
  personId: 'p1',
);

final _late = _about(
  'r1',
  'Call back about the diffuser',
  DateTime(2026, 9, 27),
);
final _later = _about('r2', 'Send her the price list', DateTime(2026, 10, 4));

class _Calls {
  final messages = <OnStep>[];
  final ticks = <OnStep>[];
  var resumes = 0;
  var notNows = 0;
  var followWiths = 0;
  var becameCustomers = 0;
  final tickedTasks = <Task>[];
  final editedTasks = <Task>[];
  var addTasks = 0;
  var retries = 0;
  final plans = <OnStep>[];
  final laters = <OnStep>[];
  final openedEvents = <String>[];
  var whatsNext = 0;
}

Future<_Calls> _pump(
  WidgetTester tester,
  WorkflowProgress? progress, {
  Person? person,
  List<Task> tasks = const [],
  bool busy = false,
  bool ticking = false,
  bool waiting = false,
  bool failed = false,
  List<CalendarEvent> events = const [],
  List<MessageTemplate> templates = const [],
}) async {
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: NextStepCard(
          person: person ?? _sarah(),
          tasks: tasks,
          progress: progress,
          today: _today,
          busy: busy,
          ticking: ticking,
          onTick: calls.ticks.add,
          onResume: () => calls.resumes++,
          onNotNow: () => calls.notNows++,
          onFollowWith: () => calls.followWiths++,
          onBecameCustomer: () => calls.becameCustomers++,
          waiting: waiting,
          onRetry: failed ? () => calls.retries++ : null,
          onTickTask: calls.tickedTasks.add,
          onEditTask: calls.editedTasks.add,
          onAddTask: () => calls.addTasks++,
          events: events,
          onPlan: calls.plans.add,
          onLater: calls.laters.add,
          onOpenEvent: calls.openedEvents.add,
          onWhatsNext: () => calls.whatsNext++,
          templates: templates,
          onMessage: calls.messages.add,
        ),
      ),
    ),
  );
  return calls;
}

void main() {
  OnStep onStep(int index, DateTime due) => OnStep(
    workflow: _samples,
    step: _samples.steps[index - 1],
    index: index,
    total: 5,
    due: due,
  );

  const offer = MessageTemplate(id: 'offer', name: 'Offer', body: 'Hi');

  OnStep withTemplate({String? eventWorkflowId, String templateId = 'offer'}) {
    final step = _samples.steps.first;
    return OnStep(
      workflow: _samples,
      step: WorkflowStep(
        id: step.id,
        position: step.position,
        label: step.label,
        days: step.days,
        eventWorkflowId: eventWorkflowId,
        messageTemplateId: templateId,
      ),
      index: 1,
      total: 5,
      due: _today,
    );
  }

  final more = find.byTooltip(RegExp('^More for '));

  testWidgets('busy with Plan or Later: the ring stays empty and inert', (
    tester,
  ) async {
    await _pump(
      tester,
      withTemplate(eventWorkflowId: 'unboxing'),
      busy: true,
      templates: const [offer],
    );

    final ring = tester.widget<TickRing>(find.byType(TickRing));
    expect(ring.selected, isFalse);
    expect(ring.onPressed, isNull);
  });

  testWidgets('its own tick in flight: the ring fills', (tester) async {
    await _pump(tester, onStep(2, _today), busy: true, ticking: true);

    final ring = tester.widget<TickRing>(find.byType(TickRing));
    expect(ring.selected, isTrue);
    expect(ring.onPressed, isNull);
  });

  testWidgets('plain step: ring, Later in menu', (tester) async {
    final on = onStep(2, _today);
    final calls = await _pump(tester, on);

    expect(find.byTooltip('Mark "${on.label}" done'), findsOneWidget);
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(calls.laters.single.step.id, on.step.id);
  });

  testWidgets('event step: ring, Plan helper, Later in menu', (tester) async {
    final on = withTemplate(eventWorkflowId: 'unboxing', templateId: 'gone');
    final calls = await _pump(tester, on);

    expect(find.byType(TickRing), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Plan'));
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(calls.plans.single.step.id, on.step.id);
    expect(calls.laters.single.step.id, on.step.id);
  });

  testWidgets('step with template: Message helper and ring', (tester) async {
    final on = withTemplate();
    final calls = await _pump(tester, on, templates: const [offer]);

    expect(find.byTooltip('Mark "${on.label}" done'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Message'));
    await tester.tap(find.byType(TickRing));

    expect(calls.messages.single.step.id, on.step.id);
    expect(calls.ticks.single.step.id, on.step.id);
  });

  testWidgets('event step with template: Plan, then Message', (tester) async {
    await _pump(
      tester,
      withTemplate(eventWorkflowId: 'unboxing'),
      templates: const [offer],
    );

    expect(
      tester.getTopLeft(find.text('Plan')).dx,
      lessThan(tester.getTopLeft(find.text('Message')).dx),
    );
  });

  testWidgets('busy: helpers and menu disabled', (tester) async {
    final calls = await _pump(
      tester,
      withTemplate(eventWorkflowId: 'unboxing'),
      templates: const [offer],
      busy: true,
    );

    for (final label in ['Plan', 'Message']) {
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, label),
      );
      expect(button.onPressed, isNull, reason: label);
    }
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(calls.laters, isEmpty);
  });

  testWidgets('a template id with no template: no Message', (tester) async {
    await _pump(
      tester,
      withTemplate(templateId: 'gone'),
      templates: const [offer],
    );

    expect(find.text('Message'), findsNothing);
  });

  testWidgets('on a step: its name, where it is, when it is due', (
    tester,
  ) async {
    final calls = await _pump(tester, onStep(4, _today));

    expect(find.text('Next step'), findsOneWidget);
    expect(find.text('Ask how the samples went'), findsOneWidget);
    // Where it is goes on the step's row, under when: the header also sits
    // above the tasks.
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Samples workflow · step 4 of 5'), findsOneWidget);
    expect(find.byIcon(Icons.route_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Mark "Ask how the samples went" done'));

    expect(calls.ticks.single.step.id, 'samples-4');
  });

  testWidgets('late, with the step\'s note', (tester) async {
    final step = OnStep(
      workflow: _samples,
      step: const WorkflowStep(
        id: 'samples-1',
        position: 1,
        label: 'Send a first message',
        days: 0,
        note: 'Keep it short',
      ),
      index: 1,
      total: 5,
      due: _today.subtract(const Duration(days: 3)),
    );
    await _pump(tester, step);

    // The note is the reason; when, the chip.
    expect(find.text('Keep it short'), findsOneWidget);
    expect(find.widgetWithText(DateChip, '3 days late'), findsOneWidget);
    expect(find.text('Samples workflow · step 1 of 5'), findsOneWidget);
  });

  testWidgets('when is a chip: accent late, amber today, neutral later', (
    tester,
  ) async {
    await _pump(tester, onStep(4, _today), tasks: [_late, _later]);

    ChipTone tone(String label) => tester
        .widget<LoomiaChip>(
          find.descendant(
            of: find.widgetWithText(DateChip, label),
            matching: find.byType(LoomiaChip),
          ),
        )
        .tone;
    expect(tone('2 days late'), ChipTone.accent);
    expect(tone('Due today'), ChipTone.primary);
    expect(tone('Due in 5 days'), ChipTone.neutral);
  });

  testWidgets('ticking: the ring stays filled and takes no second tap', (
    tester,
  ) async {
    await _pump(tester, onStep(2, _today), busy: true, ticking: true);

    final ring = tester.widget<IconButton>(
      find.descendant(
        of: find.byType(TickRing),
        matching: find.byType(IconButton),
      ),
    );
    expect((ring.isSelected, ring.onPressed), (true, null));
  });

  testWidgets('a prospect done: how did it end, two ways on', (tester) async {
    final calls = await _pump(tester, Done(_samples));

    expect(find.text('Samples — done'), findsOneWidget);
    expect(find.text('How did it end with Sarah?'), findsOneWidget);
    expect(
      find.text(
        'All 5 steps are done. Their notes and history stay whatever you pick.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Became a customer'));
    await tester.tap(find.text('Not now'));

    expect(calls.becameCustomers, 1);
    expect(calls.notNows, 1);
  });

  testWidgets('a customer done: follow with something else', (tester) async {
    final calls = await _pump(
      tester,
      Done(_newCustomer),
      person: _sarah(stage: Stage.customer),
    );

    expect(find.text('New customer — done'), findsOneWidget);
    expect(find.text('All 4 steps are done with Sarah.'), findsOneWidget);
    await tester.tap(find.text('Follow with…'));

    expect(calls.followWiths, 1);
  });

  testWidgets('paused: since when, and Resume', (tester) async {
    final calls = await _pump(tester, Paused(DateTime(2026, 7, 12, 10)));

    expect(find.text('Paused since July 12'), findsOneWidget);
    await tester.tap(find.text('Resume'));

    expect(calls.resumes, 1);
  });

  testWidgets('no workflow: nothing planned, follow with', (tester) async {
    final calls = await _pump(tester, null);

    expect(find.text('Nothing planned'), findsOneWidget);
    await tester.tap(find.text('Follow with…'));

    expect(calls.followWiths, 1);
  });

  group('tasks about her (#607)', () {
    final tasks = [_late, _later];

    testWidgets('sorted with the step by day, each with its date chip', (
      tester,
    ) async {
      await _pump(tester, onStep(4, _today), tasks: tasks);

      final late = tester.getTopLeft(find.text(_late.title)).dy;
      final later = tester.getTopLeft(find.text(_later.title)).dy;
      final step = tester.getTopLeft(find.text('Ask how the samples went')).dy;
      expect(late, lessThan(step));
      expect(step, lessThan(later));
      expect(find.text('2 days late'), findsOneWidget);
      expect(find.text('Due in 5 days'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsNWidgets(2));
      // The mockup's chips (contact_mobile_*), the step's included.
      expect(find.byType(DateChip), findsNWidgets(3));
      expect(find.text('Next step'), findsOneWidget);
      expect(find.text('Add a task'), findsOneWidget);
    });

    testWidgets('a repeating one shows the repeat icon (#486)', (tester) async {
      final monthly = _about(
        'r3',
        'Ask how the oils go',
        DateTime(2026, 10, 4),
        repeat: (
          every: 1,
          unit: RepeatUnit.month,
          from: DateTime(2026, 9, 3),
          until: null,
          scheduledOn: DateTime(2026, 10, 3),
        ),
      );
      await _pump(tester, onStep(4, _today), tasks: [_late, monthly]);

      final icon = tester.widget<Icon>(find.byIcon(Icons.repeat_rounded));
      expect(icon.semanticLabel, 'Every month on the 3rd');
      expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
    });

    testWidgets('on the same day, the step first', (tester) async {
      await _pump(tester, onStep(4, _later.dueOn), tasks: tasks);

      final later = tester.getTopLeft(find.text(_later.title)).dy;
      final step = tester.getTopLeft(find.text('Ask how the samples went')).dy;
      expect(step, lessThan(later));
    });

    testWidgets('tick, edit and add', (tester) async {
      final calls = await _pump(tester, onStep(4, _today), tasks: tasks);

      await tester.tap(find.byTooltip('Mark "${_late.title}" done'));
      await tester.tap(find.text(_later.title));
      await tester.tap(find.text('Add a task'));

      expect(calls.tickedTasks, [_late]);
      expect(calls.editedTasks, [_later]);
      expect(calls.addTasks, 1);
      expect(calls.ticks, isEmpty);
    });

    testWidgets('kept while paused, when done, and with no workflow, which '
        'then reads No workflow', (tester) async {
      for (final progress in <WorkflowProgress?>[
        Paused(DateTime.utc(2026, 9)),
        Done(_samples),
        null,
      ]) {
        await _pump(tester, progress, tasks: tasks);
        expect(find.text(_late.title), findsOneWidget);
        expect(find.text('Add a task'), findsOneWidget);
      }
      expect(find.text('No workflow'), findsOneWidget);
      expect(find.text('Nothing planned'), findsNothing);
    });

    testWidgets('with none and no workflow: Nothing planned', (tester) async {
      await _pump(tester, null);
      expect(find.text('Nothing planned'), findsOneWidget);
      expect(find.text('Add a task'), findsOneWidget);
    });

    testWidgets('there while the workflows load, and when they failed', (
      tester,
    ) async {
      await _pump(tester, null, tasks: tasks, waiting: true);
      expect(find.text(_late.title), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final calls = await _pump(
        tester,
        null,
        tasks: tasks,
        waiting: true,
        failed: true,
      );
      // The card resizes from the spinner to the message.
      await tester.pumpAndSettle();
      expect(find.text(_late.title), findsOneWidget);
      expect(find.text("Couldn't load the workflows"), findsOneWidget);
      expect(find.text('Nothing planned'), findsNothing);
      await tester.tap(find.text('Try again'));
      expect(calls.retries, 1);
    });
  });

  group('an event step', () {
    const book = WorkflowStep(
      id: 'book',
      position: 1,
      label: 'Book the unboxing call',
      days: 0,
      eventWorkflowId: 'unboxing',
    );
    final flow = Workflow(
      id: 'new-customer',
      stage: Stage.customer,
      name: 'New customer',
      isDefault: true,
      steps: const [book],
    );
    final julie = Person(
      id: 'p1',
      name: 'Julie Martin',
      stage: Stage.customer,
      stageSince: DateTime.utc(2026, 9),
      place: (
        workflowId: 'new-customer',
        atPosition: 1,
        lastTick: DateTime(2026, 9, 20),
      ),
    );
    final on = OnStep(
      workflow: flow,
      step: book,
      index: 1,
      total: 3,
      due: _today,
    );

    testWidgets('to plan: the ring ticks it', (tester) async {
      final calls = await _pump(tester, on, person: julie);

      await tester.tap(find.byTooltip('Mark "Book the unboxing call" done'));

      expect(calls.ticks.single.step.id, 'book');
    });

    testWidgets('missed: Book again, with the event', (tester) async {
      await _pump(
        tester,
        on,
        person: julie,
        events: [
          CalendarEvent(
            id: 'e1',
            title: 'Unboxing call — Julie',
            startsAt: DateTime(2026, 9, 22, 19),
            eventWorkflowId: 'unboxing',
            doneAt: DateTime(2026, 9, 22, 21),
            attendees: const [Attendee(personId: 'p1')],
          ),
        ],
      );

      expect(
        find.text('Book again · missed Unboxing call — Julie on Tue'),
        findsOneWidget,
      );
    });

    testWidgets('planned: the event and when; it opens; no buttons', (
      tester,
    ) async {
      final calls = await _pump(
        tester,
        Planned(workflow: flow, step: book, index: 1, total: 3, eventId: 'e2'),
        person: julie,
        events: [
          CalendarEvent(
            id: 'e2',
            title: 'Unboxing call — Julie',
            startsAt: DateTime(2026, 10, 6, 19),
            eventWorkflowId: 'unboxing',
          ),
        ],
      );

      expect(find.text('Unboxing call — Julie'), findsOneWidget);
      expect(
        find.textContaining('Planned · Tuesday, October 6'),
        findsOneWidget,
      );
      expect(find.text('Plan'), findsNothing);
      await tester.tap(find.text('Unboxing call — Julie'));
      expect(calls.openedEvents, ['e2']);
    });
  });

  testWidgets('done and asked what comes next: Choose opens the sheet', (
    tester,
  ) async {
    final calls = await _pump(
      tester,
      Done(_samples),
      person: Person(
        id: 'p1',
        name: 'Sarah Martin',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026, 3, 4),
        needsNext: true,
      ),
    );

    expect(find.text("What's next for Sarah?"), findsOneWidget);
    expect(find.text('Samples is done'), findsOneWidget);
    expect(find.text('Became a customer'), findsNothing);
    await tester.tap(find.text('Choose'));

    expect(calls.whatsNext, 1);
  });
}
