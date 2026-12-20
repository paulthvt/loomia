import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/today/domain/due.dart';
import 'package:loomia/features/today/presentation/today_page.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../../load_fonts.dart';

final _now = DateTime(2026, 10, 20, 9);
final _today = DateTime(2026, 10, 20);

Person _anna({Stage stage = Stage.prospect}) => Person(
  id: 'p1',
  name: 'Anna',
  stage: stage,
  stageSince: DateTime.utc(2026, 9),
  place: (workflowId: 'w', atPosition: 1, lastTick: _today),
);

Workflow _flow({String? template, String? event}) => Workflow(
  id: 'w',
  stage: Stage.prospect,
  name: 'Samples',
  isDefault: true,
  steps: [
    WorkflowStep(
      id: 's1',
      position: 1,
      label: 'Book the call',
      days: 0,
      messageTemplateId: template,
      eventWorkflowId: event,
    ),
  ],
);

DueStep _step({String? template, String? event}) {
  final flow = _flow(template: template, event: event);
  return DueStep(
    _anna(),
    OnStep(
      workflow: flow,
      step: flow.steps.first,
      index: 1,
      total: 1,
      due: _today,
    ),
  );
}

final _loyalty = DueLoyalty(
  _anna(stage: Stage.customer),
  DateTime(2026, 10, 22),
);

final _date = DueDate(
  _anna(stage: Stage.customer),
  const PersonDate(
    id: 'd1',
    kind: DateKind.birthday,
    month: 10,
    day: 22,
    year: 1985,
    remindAhead: 3,
    updatedAt: '',
  ),
  DateTime(2026, 10, 22),
);

final _followUp = DueFollowUp(
  _anna(),
  CalendarEvent(
    id: 'e1',
    title: 'Huiles et sommeil',
    startsAt: DateTime(2026, 10, 22, 19),
  ),
  Attendee(
    personId: 'p1',
    going: false,
    invitedOn: DateTime(2026, 10, 17),
    followUpOn: _today,
  ),
);

final _next = DueNext(_anna(), _flow());

final _task = DueTask(
  _anna(),
  Task(
    id: 't1',
    title: 'Call her',
    note: null,
    dueOn: _today,
    doneOn: null,
    createdAt: DateTime.utc(2026, 10),
    personId: 'p1',
  ),
);

const _offer = MessageTemplate(id: 'offer', name: 'Offer', body: 'Hi!');

/// Today with [due] alone; returns what the controller was asked.
Future<List<String>> _pump(
  WidgetTester tester,
  Due due, {
  Set<String> busy = const {},
  Set<String> ticking = const {},
  double width = 390,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: TodayView(
        due: AsyncData([due]),
        tasks: const AsyncData([]),
        now: _now,
        firstName: 'Pauline',
        busy: busy,
        ticking: ticking,
        templates: const [_offer],
        onTick: (_) => calls.add('tick'),
        onGoing: (_) => calls.add('going'),
        onFollowedUp: (_) => calls.add('followedUp'),
        onRemoveInvite: (_) => calls.add('remove'),
        onPlan: (_) => calls.add('plan'),
        onLater: (_) => calls.add('later'),
        onMessage: (_) => calls.add('message'),
        onMessageDate: (_) => calls.add('messageDate'),
        onNext: (_) => calls.add('next'),
        onOpen: (_) {},
        onRetry: () {},
        onRefresh: () async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

final _more = find.descendant(
  of: find.byType(ActionItem),
  matching: find.byTooltip('More'),
);

void main() {
  // Real glyph widths: the one-line helpers test measures them.
  setUpAll(loadAppFonts);

  // What each card offers, and the controller call each control makes.
  final cards =
      <
        ({
          String what,
          Due due,
          (String, String)? ring,
          List<(String, String)> helpers,
          List<(String, String)> menu,
        })
      >[
        (
          what: 'a plain step',
          due: _step(),
          ring: ('Mark "Book the call" done', 'tick'),
          helpers: [],
          menu: [('Later', 'later')],
        ),
        (
          what: 'a step with a template',
          due: _step(template: 'offer'),
          ring: ('Mark "Book the call" done', 'tick'),
          helpers: [('Message', 'message')],
          menu: [('Later', 'later')],
        ),
        (
          what: 'an event step',
          due: _step(template: 'offer', event: 'workshop'),
          ring: ('Mark "Book the call" done', 'tick'),
          helpers: [('Plan', 'plan'), ('Message', 'message')],
          menu: [('Later', 'later')],
        ),
        (
          what: 'an LRP renewal',
          due: _loyalty,
          ring: null,
          helpers: [],
          menu: [('Later', 'later')],
        ),
        (
          what: 'a date',
          due: _date,
          ring: ('Mark as done', 'tick'),
          helpers: [('Message', 'messageDate')],
          menu: [('Later', 'later')],
        ),
        (
          what: 'a follow-up',
          due: _followUp,
          ring: ('Followed up', 'followedUp'),
          helpers: [('Going', 'going')],
          menu: [('Later', 'later'), ('Remove', 'remove')],
        ),
        (
          what: "what's next",
          due: _next,
          ring: null,
          helpers: [],
          menu: [('Later', 'later')],
        ),
        (
          what: 'a task',
          due: _task,
          ring: ('Mark "Call her" done', 'tick'),
          helpers: [],
          menu: [],
        ),
      ];

  for (final card in cards) {
    testWidgets('${card.what}: the ring, its helpers and its menu', (
      tester,
    ) async {
      final calls = await _pump(tester, card.due);
      final expected = <String>[];

      if (card.ring case (final tooltip, final call)) {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump();
        expected.add(call);
      } else if (card.due is DueLoyalty) {
        // Its tooltip says the renewal; it ticks all the same.
        await tester.tap(find.byType(TickRing));
        await tester.pump();
        expected.add('tick');
      } else {
        expect(find.byType(TickRing), findsNothing);
      }

      final buttons = find.descendant(
        of: find.byType(ActionItem),
        matching: find.byType(FilledButton),
      );
      expect(
        [
          for (final button in tester.widgetList<FilledButton>(buttons))
            (button.child! as Text).data!,
        ],
        [for (final (label, _) in card.helpers) label],
      );
      for (final (label, call) in card.helpers) {
        await tester.tap(find.widgetWithText(FilledButton, label));
        await tester.pump();
        expected.add(call);
      }

      if (card.menu.isEmpty) {
        expect(_more, findsNothing);
      } else {
        await tester.tap(_more);
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate((w) => w is PopupMenuItem),
          findsNWidgets(card.menu.length),
        );
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();
      }
      for (final (label, call) in card.menu) {
        await tester.tap(_more);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expected.add(call);
      }

      expect(calls, expected);
    });
  }

  testWidgets('no stage chip on Today rows: a badge on the avatar', (
    tester,
  ) async {
    await _pump(tester, _step());

    expect(find.text('Prospect'), findsNothing);
    expect(find.byType(SproutIcon), findsOneWidget);
  });

  for (final due in [_step(template: 'offer', event: 'workshop'), _followUp]) {
    testWidgets('busy card disables everything: ${due.runtimeType}', (
      tester,
    ) async {
      await _pump(tester, due, busy: {due.key});

      final ring = tester.widget<TickRing>(find.byType(TickRing));
      expect(ring.onPressed, isNull);
      // Busy with something else than the ring: it stays empty.
      expect(ring.selected, isFalse);
      for (final button in tester.widgetList<FilledButton>(
        find.byType(FilledButton),
      )) {
        expect(button.onPressed, isNull);
      }
      await tester.tap(_more);
      await tester.pumpAndSettle();
      final entries = tester.widgetList<PopupMenuItem<VoidCallback?>>(
        find.byWidgetPredicate((w) => w is PopupMenuItem),
      );
      expect(entries, isNotEmpty);
      for (final entry in entries) {
        expect(entry.enabled, isFalse);
      }
    });
  }

  for (final due in [_step(), _date, _followUp]) {
    testWidgets('a ring in flight fills: ${due.runtimeType}', (tester) async {
      await _pump(tester, due, busy: {due.key}, ticking: {due.key});

      final ring = tester.widget<TickRing>(find.byType(TickRing));
      expect(ring.selected, isTrue);
      expect(ring.onPressed, isNull);
    });
  }

  testWidgets('Plan and Message share one line on a phone, large text', (
    tester,
  ) async {
    await _pump(
      tester,
      _step(template: 'offer', event: 'workshop'),
      width: 360,
      textScale: 1.3,
    );

    final plan = tester.getRect(find.widgetWithText(FilledButton, 'Plan'));
    final message = tester.getRect(
      find.widgetWithText(FilledButton, 'Message'),
    );
    expect(message.top, plan.top);
    // Under the controls, not beside them.
    expect(message.right, greaterThan(tester.getRect(_more).left));
    expect(tester.takeException(), isNull);
  });
}
