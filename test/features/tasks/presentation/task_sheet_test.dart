import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/notifications/data/notifications_repository.dart';
import 'package:loomia/features/notifications/data/push.dart';
import 'package:loomia/features/notifications/domain/notification_settings.dart';
import 'package:loomia/features/notifications/presentation/notifications_controller.dart';
import 'package:loomia/features/tasks/data/task_repository.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_sheet.dart';
import 'package:loomia/features/tasks/presentation/tasks_controller.dart';
import 'package:loomia/features/workflows/domain/progress.dart' show addDays;
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/fake_auth_repository.dart';
import '../../calendar/fake_follow_up_repository.dart';
import '../../contacts/fake_people_repository.dart';
import '../../notifications/fake_notifications_repository.dart';
import '../../notifications/fake_push.dart';
import '../fake_task_repository.dart';

const _account = Account(firstName: 'Pauline', email: 'p@example.com');

String _written(DateTime day) =>
    (day.year == today().year
            ? DateFormat.MMMMEEEEd('en')
            : DateFormat.yMMMMEEEEd('en'))
        .format(day);

Future<void> _pumpHarness(
  WidgetTester tester, {
  required FakeTaskRepository tasks,
  required Future<void> Function(BuildContext context) open,
  FakePush? push,
  FakeNotificationsRepository? notifications,
  FakeFollowUpRepository? followUps,
  FakePeopleRepository? people,
}) async {
  final auth = FakeAuthRepository()
    ..session = true
    ..account = _account;
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        taskRepositoryProvider.overrideWithValue(tasks),
        peopleRepositoryProvider.overrideWithValue(
          people ?? FakePeopleRepository(),
        ),
        followUpRepositoryProvider.overrideWithValue(
          followUps ?? FakeFollowUpRepository(),
        ),
        pushProvider.overrideWithValue(push ?? FakePush()),
        notificationsRepositoryProvider.overrideWithValue(
          notifications ?? FakeNotificationsRepository(),
        ),
        deviceTimeZoneProvider.overrideWith((ref) async => 'Europe/Paris'),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Consumer(
          builder: (context, ref, _) {
            // Load the provider like the real screen would.
            ref.watch(tasksProvider(ref.watch(accountProvider)?.email));
            return Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async => open(context),
                  child: const Text('Open'),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  late FakeTaskRepository tasks;

  final whatField = find.descendant(
    of: find.widgetWithText(LabeledField, 'What'),
    matching: find.byType(TextFormField),
  );

  final noteField = find.descendant(
    of: find.widgetWithText(LabeledField, 'Note (optional)'),
    matching: find.byType(TextFormField),
  );

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
  }

  setUp(() => tasks = FakeTaskRepository());

  group('a follow-up for a connected teammate (#574)', () {
    const julie = (personId: 'p1', name: 'Julie');

    testWidgets('no teammate: no choice', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) =>
            showTask(context, day: DateTime(2026, 12, 5), eventId: 'e1'),
      );

      expect(find.text('For me'), findsNothing);
    });

    testWidgets('teammate: For me by default, the usual fields', (
      tester,
    ) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(
          context,
          day: DateTime(2026, 12, 5),
          eventId: 'e1',
          teammate: julie,
        ),
      );

      final choice = tester.widget<SegmentedButton<bool>>(
        find.byType(SegmentedButton<bool>),
      );
      expect(choice.selected, {false});
      expect(find.text('For Julie'), findsOneWidget);
      expect(noteField, findsOneWidget);
    });

    testWidgets('For Julie: what and day only, Send to Julie', (tester) async {
      final followUps = FakeFollowUpRepository();
      await _pumpHarness(
        tester,
        tasks: tasks,
        followUps: followUps,
        open: (context) => showTask(
          context,
          day: DateTime(2026, 12, 5),
          eventId: 'e1',
          teammate: julie,
        ),
      );

      await tester.tap(find.text('For Julie'));
      await tester.pumpAndSettle();
      expect(noteField, findsNothing);
      expect(
        find.text('Julie will find it in their tasks, on that day.'),
        findsOneWidget,
      );

      await tester.enterText(whatField, 'Pick her kit');
      await tester.tap(find.widgetWithText(FilledButton, 'Send to Julie'));
      await tester.pumpAndSettle();

      expect(
        followUps.calls,
        contains('send(e1, p1, Pick her kit, 2026-12-05)'),
      );
      expect(tasks.calls.where((c) => c.startsWith('add')), isEmpty);
      expect(find.text('Send to Julie'), findsNothing);
      expect(find.text("Added to Julie's tasks"), findsOneWidget);
    });

    testWidgets('a long name fits a small phone', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(
          context,
          day: DateTime(2026, 12, 5),
          eventId: 'e1',
          teammate: (personId: 'p1', name: 'Marie-Christine'),
        ),
      );
      await tester.tap(find.textContaining('Marie-Christine').first);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Send to Marie-Christine'), findsOneWidget);
    });

    testWidgets('a refused send keeps the sheet', (tester) async {
      final followUps = FakeFollowUpRepository()
        ..failWith = SendFailure.refused;
      await _pumpHarness(
        tester,
        tasks: tasks,
        followUps: followUps,
        open: (context) => showTask(
          context,
          day: DateTime(2026, 12, 5),
          eventId: 'e1',
          teammate: julie,
        ),
      );

      await tester.tap(find.text('For Julie'));
      await tester.pumpAndSettle();
      await tester.enterText(whatField, 'Pick her kit');
      await tester.tap(find.widgetWithText(FilledButton, 'Send to Julie'));
      await tester.pumpAndSettle();

      expect(
        find.text("Couldn't add it to Julie's tasks. Try again later."),
        findsOneWidget,
      );
      expect(find.text('Pick her kit'), findsOneWidget);
    });
  });

  group('who it is about (#607)', () {
    final cecile = Person(
      id: 'p1',
      name: 'Cécile Marle',
      stage: Stage.team,
      stageSince: DateTime.utc(2026, 9),
    );

    testWidgets('from Today: no one, then a person picked', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        people: FakePeopleRepository([cecile]),
        open: (context) => showTask(context, day: DateTime(2026, 12, 5)),
      );

      expect(find.text('No one'), findsOneWidget);
      await tester.tap(find.text('No one'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cécile Marle'));
      await tester.pumpAndSettle();
      await tester.enterText(whatField, 'Call back');
      await save(tester);

      expect(tasks.calls, contains('add(Call back, 2026-12-05, person: p1)'));
    });

    testWidgets('from her page: about her already, and clearable', (
      tester,
    ) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        people: FakePeopleRepository([cecile]),
        open: (context) =>
            showTask(context, day: DateTime(2026, 12, 5), about: cecile),
      );

      expect(find.text('Cécile Marle'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove the person'));
      await tester.pumpAndSettle();
      await tester.enterText(whatField, 'Order flyers');
      await save(tester);

      expect(tasks.calls, contains('add(Order flyers, 2026-12-05)'));
    });

    testWidgets('editing keeps who it is about', (tester) async {
      final task = await tasks.add((
        title: 'Call back',
        note: null,
        dueOn: DateTime(2026, 12, 5),
        dueTime: null,
        alert: true,
        repeat: null,
      ), personId: 'p1');
      await _pumpHarness(
        tester,
        tasks: tasks,
        people: FakePeopleRepository([cecile]),
        open: (context) =>
            showTask(context, day: DateTime(2026, 12, 5), editing: task),
      );

      expect(find.text('Cécile Marle'), findsOneWidget);
      await save(tester);
      expect(tasks.store[task.id]!.personId, 'p1');
    });
  });

  testWidgets('adds a follow-up for the event', (tester) async {
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) =>
          showTask(context, day: DateTime(2026, 12), eventId: 'e1'),
    );

    await tester.enterText(whatField, 'Call');
    await save(tester);

    expect(tasks.calls, contains('add(Call, 2026-12-01, event: e1)'));
  });

  testWidgets('a field in the sheet has a visible box at rest', (tester) async {
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: DateTime(2026, 10, 30)),
    );

    // The sheet is white like the field, so only the hairline shows it.
    final decorator = tester.widget<InputDecorator>(
      find.descendant(of: whatField, matching: find.byType(InputDecorator)),
    );
    final border = decorator.decoration.enabledBorder;
    expect(border, isA<OutlineInputBorder>());
    expect(border!.borderSide.style, BorderStyle.solid);
    expect(border.borderSide.width, greaterThan(0));
    expect(border.borderSide.color.a, greaterThan(0));
  });

  testWidgets('new task: "  " shows taskTitleRequired and saves nothing', (
    tester,
  ) async {
    final day = DateTime(2026, 10, 30);
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: day),
    );

    expect(find.text('New task'), findsOneWidget);
    await tester.enterText(whatField, '  ');
    await save(tester);

    expect(find.text('Say what to do'), findsOneWidget);
    expect(tasks.calls.where((c) => c.startsWith('add')), isEmpty);
  });

  testWidgets('new task: "  Order flyers " saves trimmed with given day', (
    tester,
  ) async {
    final day = DateTime(2026, 10, 30);
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: day),
    );

    await tester.enterText(whatField, '  Order flyers ');
    await save(tester);

    expect(tasks.calls, contains('add(Order flyers, 2026-10-30)'));
    expect(tasks.store.values.first.title, 'Order flyers');
    expect(tasks.store.values.first.note, isNull);
    expect(tasks.store.values.first.dueOn, day);
    expect(find.text('New task'), findsNothing);
  });

  testWidgets('new task: note "  " saves as null', (tester) async {
    final day = DateTime(2026, 11, 1);
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: day),
    );

    await tester.enterText(whatField, 'Buy stamps');
    await tester.enterText(noteField, '  ');
    await save(tester);

    expect(tasks.store.values.first.title, 'Buy stamps');
    expect(tasks.store.values.first.note, isNull);
  });

  testWidgets('new task: note with text saves trimmed', (tester) async {
    final day = DateTime(2026, 11, 1);
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: day),
    );

    await tester.enterText(whatField, 'Buy stamps');
    await tester.enterText(noteField, '  At the post office  ');
    await save(tester);

    expect(tasks.store.values.first.note, 'At the post office');
  });

  testWidgets('editing: shows title, note and day', (tester) async {
    final task = await tasks.add((
      title: 'Review contract',
      note: 'Check clause 3',
      dueOn: DateTime(2026, 11, 5),
      dueTime: null,
      alert: true,
      repeat: null,
    ));
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) =>
          showTask(context, day: DateTime(2026, 11, 1), editing: task),
    );

    expect(find.text('Edit task'), findsOneWidget);
    expect(find.text('Review contract'), findsOneWidget);
    expect(find.text('Check clause 3'), findsOneWidget);
    expect(find.text(_written(DateTime(2026, 11, 5))), findsOneWidget);
  });

  testWidgets('editing: Save writes the change', (tester) async {
    final task = await tasks.add((
      title: 'Old title',
      note: 'Old note',
      dueOn: DateTime(2026, 11, 5),
      dueTime: null,
      alert: true,
      repeat: null,
    ));
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) =>
          showTask(context, day: DateTime(2026, 11, 1), editing: task),
    );

    await tester.enterText(whatField, 'New title');
    await tester.enterText(noteField, 'New note');
    await tester.ensureVisible(find.text('Tomorrow'));
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();
    await save(tester);

    expect(
      tasks.calls.last,
      'update(${task.id}, New title, ${_day(addDays(today(), 1))})',
    );
    expect(tasks.store[task.id]!.title, 'New title');
    expect(tasks.store[task.id]!.note, 'New note');
    expect(find.text('Edit task'), findsNothing);
  });

  testWidgets('failed save shows failure copy and keeps sheet open', (
    tester,
  ) async {
    tasks.failWith = PeopleFailure.network;
    await _pumpHarness(
      tester,
      tasks: tasks,
      open: (context) => showTask(context, day: DateTime(2026, 11, 1)),
    );

    await tester.enterText(whatField, 'Test task');
    await save(tester);

    expect(
      find.text("Couldn't save. Check your connection and try again."),
      findsOneWidget,
    );
    expect(find.text('New task'), findsOneWidget);
  });

  group('repeat (#376)', () {
    final repeatSwitch = find.widgetWithText(SwitchListTile, 'Repeat');
    final everyField = find.descendant(
      of: find.widgetWithText(LabeledField, 'Repeats every'),
      matching: find.byType(TextFormField),
    );

    Future<void> turnOn(WidgetTester tester) async {
      await tester.ensureVisible(repeatSwitch);
      await tester.tap(repeatSwitch);
      await tester.pumpAndSettle();
    }

    Future<void> pickUnit(WidgetTester tester, String unit) async {
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<RepeatUnit>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<RepeatUnit>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(unit).last);
      await tester.pumpAndSettle();
    }

    /// Due on the 3rd of November, or [on]: a test that moves it to Tomorrow
    /// needs a day that isn't tomorrow already.
    Future<Task> lavender({DateTime? on}) => tasks.add((
      title: 'Restock lavender',
      note: null,
      dueOn: on ?? DateTime(2026, 11, 3),
      dueTime: null,
      alert: true,
      repeat: (
        every: 1,
        unit: RepeatUnit.month,
        from: DateTime(2026, 10, 3),
        until: null,
        scheduledOn: on ?? DateTime(2026, 11, 3),
      ),
    ));

    testWidgets('off by default; on shows every 1 week, the line and Never', (
      tester,
    ) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: DateTime(2026, 10, 30)),
      );
      expect(tester.widget<SwitchListTile>(repeatSwitch).value, isFalse);
      expect(find.text('Repeats every'), findsNothing);

      await turnOn(tester);

      expect(find.text('Repeats every'), findsOneWidget);
      expect(tester.widget<TextFormField>(everyField).controller!.text, '1');
      expect(find.text('Every week on Friday'), findsOneWidget);
      expect(
        tester
            .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
            .groupValue,
        isFalse,
      );
    });

    testWidgets('the number and unit change the line', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: DateTime(2026, 10, 3)),
      );
      await turnOn(tester);
      await tester.enterText(everyField, '3');
      await pickUnit(tester, 'month');

      expect(find.text('months'), findsOneWidget);
      expect(find.text('Every 3 months on the 3rd'), findsOneWidget);
    });

    testWidgets('0 is refused and nothing is saved', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: DateTime(2026, 10, 30)),
      );
      await tester.enterText(whatField, 'Restock');
      await turnOn(tester);
      await tester.enterText(everyField, '0');
      await save(tester);

      expect(find.text('From 1 to 99'), findsOneWidget);
      expect(tasks.calls.where((c) => c.startsWith('add')), isEmpty);
    });

    testWidgets('a new repeating task counts from its day', (tester) async {
      final day = DateTime(2026, 11, 3);
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: day),
      );
      await tester.enterText(whatField, 'Restock lavender');
      await turnOn(tester);
      await pickUnit(tester, 'month');
      await save(tester);

      final saved = tasks.store.values.single.repeat!;
      expect(saved.every, 1);
      expect(saved.unit, RepeatUnit.month);
      expect(saved.from, day);
      expect(saved.scheduledOn, day);
      expect(saved.until, isNull);
    });

    testWidgets('Ends On picks a date', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: DateTime(2026, 11, 3)),
      );
      await tester.enterText(whatField, 'Restock lavender');
      await turnOn(tester);
      await tester.ensureVisible(find.text('On'));
      await tester.tap(find.text('On'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Dec 20, 2026'), findsOneWidget);
      await save(tester);
      expect(tasks.store.values.single.repeat!.until, DateTime(2026, 12, 20));
    });

    testWidgets('moving the day, This task: postponed, schedule kept', (
      tester,
    ) async {
      final due = addDays(today(), 5);
      final task = await lavender(on: due);
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );
      await tester.ensureVisible(find.text('Tomorrow'));
      await tester.tap(find.text('Tomorrow'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(find.text('Change a repeating task'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();

      final saved = tasks.store[task.id]!;
      expect(saved.dueOn, addDays(today(), 1));
      expect(saved.repeat!.from, DateTime(2026, 10, 3));
      expect(saved.repeat!.scheduledOn, due);
    });

    testWidgets('moving the day, following: the schedule moves', (
      tester,
    ) async {
      final task = await lavender(on: addDays(today(), 5));
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );
      await tester.ensureVisible(find.text('Tomorrow'));
      await tester.tap(find.text('Tomorrow'));
      await tester.pumpAndSettle();
      await save(tester);
      await tester.tap(find.text('This and following tasks'));
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();

      final tomorrow = addDays(today(), 1);
      final saved = tasks.store[task.id]!;
      expect(saved.dueOn, tomorrow);
      expect(saved.repeat!.from, tomorrow);
      expect(saved.repeat!.scheduledOn, tomorrow);
    });

    testWidgets('changing only the rule asks nothing', (tester) async {
      final task = await lavender();
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );
      await tester.ensureVisible(everyField);
      await tester.enterText(everyField, '2');
      await save(tester);

      expect(find.text('Change a repeating task'), findsNothing);
      final saved = tasks.store[task.id]!.repeat!;
      expect(saved.every, 2);
      expect(saved.from, DateTime(2026, 11, 3));
      expect(saved.scheduledOn, DateTime(2026, 11, 3));
    });

    testWidgets('turning repeat off saves a plain task', (tester) async {
      final task = await lavender();
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );
      await turnOn(tester); // a tap flips it off
      await save(tester);

      expect(tasks.store[task.id]!.repeat, isNull);
    });
  });

  group('a time (#377)', () {
    Future<Task> timed(DateTime at, {bool alert = true}) => tasks.add((
      title: 'Call the supplier',
      note: 'Ask about the 10 ml bottles',
      dueOn: DateTime(at.year, at.month, at.day),
      dueTime: (hour: at.hour, minute: at.minute),
      alert: alert,
      repeat: null,
    ));

    Future<void> pickFirstTime(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Add a time'));
      await tester.tap(find.text('Add a time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    final bellOn = find.byTooltip("Don't notify me");
    final bellOff = find.byTooltip('Notify me at this time');
    IconButton bell(WidgetTester tester) => tester.widget<IconButton>(
      find.ancestor(
        of: find.byWidgetPredicate(
          (w) =>
              w is Tooltip &&
              (w.message == "Don't notify me" ||
                  w.message == 'Notify me at this time'),
        ),
        matching: find.byType(IconButton),
      ),
    );

    group('the bell (#389)', () {
      final later = DateTime.now().add(const Duration(days: 2));

      testWidgets('a time shows the bell, on; no time, no bell', (
        tester,
      ) async {
        await _pumpHarness(
          tester,
          tasks: tasks,
          open: (context) => showTask(context, day: DateTime(2026, 11, 1)),
        );
        expect(bellOn, findsNothing);
        expect(bellOff, findsNothing);

        await pickFirstTime(tester);
        expect(bellOn, findsOneWidget);
      });

      testWidgets('turned off, it saves alert false', (tester) async {
        final task = await timed(later);
        await _pumpHarness(
          tester,
          tasks: tasks,
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );
        await tester.tap(bellOn);
        await tester.pumpAndSettle();
        expect(bellOff, findsOneWidget);
        await save(tester);

        expect(tasks.store[task.id]!.alert, isFalse);
      });

      testWidgets('off stays off when the time changes', (tester) async {
        final task = await timed(later, alert: false);
        await _pumpHarness(
          tester,
          tasks: tasks,
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );
        await tester.tap(find.byType(InputChip));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(bellOff, findsOneWidget);
        await save(tester);

        expect(tasks.store[task.id]!.alert, isFalse);
      });

      testWidgets('a time added again starts on', (tester) async {
        final task = await timed(later, alert: false);
        await _pumpHarness(
          tester,
          tasks: tasks,
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );
        await tester.tap(find.byTooltip('Remove the time'));
        await tester.pumpAndSettle();
        await pickFirstTime(tester);

        expect(bellOn, findsOneWidget);
      });

      testWidgets('Tasks off in Settings: greyed, with the line', (
        tester,
      ) async {
        final task = await timed(later);
        await _pumpHarness(
          tester,
          tasks: tasks,
          push: FakePush(),
          notifications: FakeNotificationsRepository(
            const NotificationSettings(tasks: false, timeZone: 'Europe/Paris'),
          ),
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );

        expect(bell(tester).onPressed, isNull);
        expect(find.text('Task notifications are off.'), findsOneWidget);
        expect(
          find.widgetWithText(TextButton, 'Turn them on in Settings'),
          findsOneWidget,
        );
        expect(
          find.text('Notifications are off on this phone.'),
          findsNothing,
          reason: 'one line at a time',
        );
      });

      testWidgets('no settings row: the bell works, no line', (tester) async {
        final task = await timed(later);
        await _pumpHarness(
          tester,
          tasks: tasks,
          push: FakePush(isAllowed: true),
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );

        expect(bell(tester).onPressed, isNotNull);
        expect(find.text('Task notifications are off.'), findsNothing);
      });

      testWidgets('turned back on, Save asks the phone', (tester) async {
        final push = FakePush();
        final task = await timed(later, alert: false);
        await _pumpHarness(
          tester,
          tasks: tasks,
          push: push,
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );
        await tester.tap(bellOff);
        await tester.pumpAndSettle();
        await save(tester);

        expect(tasks.store[task.id]!.alert, isTrue);
        expect(push.asked, 1);
      });

      testWidgets('no push here (web): the bell still shows and saves', (
        tester,
      ) async {
        final task = await timed(later);
        await _pumpHarness(
          tester,
          tasks: tasks,
          push: FakePush(isAvailable: false),
          open: (context) =>
              showTask(context, day: DateTime(2026, 11, 1), editing: task),
        );
        await tester.tap(bellOn);
        await tester.pumpAndSettle();
        await save(tester);

        expect(tasks.store[task.id]!.alert, isFalse);
      });
    });

    testWidgets('Add a time sets it; ✕ takes it off', (tester) async {
      await _pumpHarness(
        tester,
        tasks: tasks,
        open: (context) => showTask(context, day: DateTime(2026, 11, 1)),
      );
      expect(find.byType(InputChip), findsNothing);

      await pickFirstTime(tester);

      expect(find.byType(InputChip), findsOneWidget);
      expect(find.text('Add a time'), findsNothing);
      await tester.tap(find.byTooltip('Remove the time'));
      await tester.pumpAndSettle();
      expect(find.text('Add a time'), findsOneWidget);
    });

    testWidgets('a first time saves it, makes the settings row and asks', (
      tester,
    ) async {
      final push = FakePush();
      final notifications = FakeNotificationsRepository();
      await _pumpHarness(
        tester,
        tasks: tasks,
        push: push,
        notifications: notifications,
        open: (context) => showTask(context, day: DateTime(2026, 11, 1)),
      );
      await tester.enterText(whatField, 'Call the supplier');
      await pickFirstTime(tester);
      await save(tester);

      final saved = tasks.store.values.single;
      expect(saved.dueTime, isNotNull);
      expect(notifications.saved, [
        const NotificationSettings(timeZone: 'Europe/Paris'),
      ]);
      expect(push.asked, 1);
    });

    testWidgets('a task that had a time asks nothing again', (tester) async {
      final push = FakePush(isAllowed: true);
      final notifications = FakeNotificationsRepository();
      final task = await timed(DateTime.now().add(const Duration(days: 2)));
      await _pumpHarness(
        tester,
        tasks: tasks,
        push: push,
        notifications: notifications,
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );
      await tester.enterText(noteField, 'Bring the catalogue');
      await save(tester);

      expect(tasks.store[task.id]!.dueTime, task.dueTime);
      expect(notifications.saved, isEmpty);
      expect(push.asked, 0);
    });

    testWidgets('notifications off: the line, linking to Settings', (
      tester,
    ) async {
      final task = await timed(DateTime.now().add(const Duration(days: 2)));
      await _pumpHarness(
        tester,
        tasks: tasks,
        push: FakePush(),
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );

      expect(find.text('Notifications are off on this phone.'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Settings'), findsOneWidget);
    });

    testWidgets('allowed, or no push here: no line', (tester) async {
      final task = await timed(DateTime.now().add(const Duration(days: 2)));
      await _pumpHarness(
        tester,
        tasks: tasks,
        push: FakePush(isAvailable: false),
        open: (context) =>
            showTask(context, day: DateTime(2026, 11, 1), editing: task),
      );

      expect(find.text('Notifications are off on this phone.'), findsNothing);
    });
  });
}

String _day(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
