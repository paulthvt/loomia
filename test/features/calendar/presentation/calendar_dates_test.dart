import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/people_ahead.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/date_row.dart';
import 'package:loomia/features/calendar/presentation/desktop_calendar.dart';
import 'package:loomia/features/calendar/presentation/month_grid.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_row.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

final _today = DateTime(2026, 10, 7);

/// Marie's birthday, born 1985: she turns 41 on the 12th; its reminder
/// starts 3 days before, on the 9th.
final _birthday = DateTime(2026, 10, 12);
final _reminderDay = DateTime(2026, 10, 9);

final _marie = Person(
  id: 'm',
  name: 'Marie Dupont',
  stage: Stage.customer,
  stageSince: DateTime.utc(2026),
  dates: const [
    PersonDate(
      id: 'd1',
      kind: DateKind.birthday,
      month: 10,
      day: 12,
      year: 1985,
      remindAhead: 3,
      updatedAt: '',
    ),
  ],
);

final _task = Task(
  id: 't1',
  title: 'Order the new catalogues',
  note: null,
  dueOn: _birthday,
  doneOn: null,
  createdAt: DateTime(2026, 10, 1),
);

Task _taskOn(String id) => Task(
  id: id,
  title: 'Task $id',
  note: null,
  dueOn: _birthday,
  doneOn: null,
  createdAt: DateTime(2026, 10, 1),
);

Future<List<String>> _pump(
  WidgetTester tester, {
  CalendarMode mode = CalendarMode.month,
  bool desktop = false,
  DateTime? selected,
  Person? person,
  List<Task>? tasks,
  bool opens = true,
}) async {
  tester.view
    ..physicalSize = desktop ? const Size(1440, 900) : const Size(390, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  final day = selected ?? _birthday;
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: CalendarView(
          events: const AsyncData(<CalendarEvent>[]),
          tasks: tasks ?? [_task],
          people: PeopleAhead(
            people: [person ?? _marie],
            workflows: const [],
            today: _today,
          ),
          onOpenPerson: opens ? (person) => opened.add(person.id) : null,
          selection: (
            mode: mode,
            month: DateTime(2026, 10),
            day: day,
            from: day,
          ),
          today: _today,
          onSelect: (_) {},
          onShift: (_) {},
          onToday: () {},
          onOpen: (_) {},
          onAdd: (_) {},
          onAddTask: (_) {},
          onToggleTask: (_) {},
          onOpenTask: (_) {},
          onRetry: () {},
          desktop: desktop,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Finder _mark(DateTime day) => find.descendant(
  of: find.byWidgetPredicate((w) => w is DayCell && w.day == day),
  matching: find.byKey(const ValueKey('date-mark')),
);

void main() {
  group('mobile', () {
    testWidgets('the day opens on the date, all day, before its tasks', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byType(CalendarDateRow), findsOneWidget);
      expect(find.text('All day'), findsOneWidget);
      expect(find.text('Birthday · Marie Dupont'), findsOneWidget);
      expect(find.text('turns 41'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(CalendarDateRow)).dy,
        lessThan(tester.getTopLeft(find.byType(TaskRow)).dy),
      );
    });

    testWidgets('the date opens the contact', (tester) async {
      final opened = await _pump(tester);

      await tester.tap(find.text('Birthday · Marie Dupont'));

      expect(opened, ['m']);
    });

    testWidgets('without a year, no age', (tester) async {
      final date = _marie.dates.single;
      await _pump(
        tester,
        person: _marie.withDates([
          PersonDate(
            id: date.id,
            kind: date.kind,
            month: date.month,
            day: date.day,
            remindAhead: date.remindAhead,
            updatedAt: date.updatedAt,
          ),
        ]),
      );

      expect(find.text('Birthday · Marie Dupont'), findsOneWidget);
      expect(find.textContaining('turns'), findsNothing);
    });

    testWidgets('nothing to open: the date is no button', (tester) async {
      await _pump(tester, opens: false);

      expect(
        tester.widget<CalendarDateRow>(find.byType(CalendarDateRow)).onTap,
        isNull,
      );
    });

    testWidgets('the day says its date', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);

      expect(
        find.bySemanticsLabel(
          RegExp(r'^Monday, October 12, .*, Birthday · Marie Dupont$'),
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('the month marks the day, no other', (tester) async {
      await _pump(tester);

      expect(_mark(_birthday), findsOneWidget);
      expect(_mark(DateTime(2026, 10, 11)), findsNothing);
    });

    testWidgets('no person row on the reminder day, nor the date', (
      tester,
    ) async {
      await _pump(tester, selected: _reminderDay);

      expect(find.byType(ActionItem), findsNothing);
      expect(find.text('People'), findsNothing);
      expect(find.byType(CalendarDateRow), findsNothing);
      expect(find.text('Nothing planned'), findsOneWidget);
    });
  });

  group('desktop', () {
    testWidgets('a crowded month day counts the date in "+N more"', (
      tester,
    ) async {
      await _pump(
        tester,
        desktop: true,
        tasks: [for (var i = 0; i < 8; i++) _taskOn('$i')],
      );
      final more = tester.widget<Text>(
        find.textContaining(RegExp(r'^\+\d+ more$')),
      );
      final hidden = int.parse(RegExp(r'\d+').firstMatch(more.data!)![0]!);
      final shown =
          find.byType(CalendarDateChip).evaluate().length +
          find.byType(MonthTaskChip).evaluate().length;

      expect(find.byType(CalendarDateChip), findsOneWidget);
      expect(shown + hidden, 1 + 8);
    });

    testWidgets('a month day shows the chip, first name, and it opens the '
        'contact', (tester) async {
      final opened = await _pump(tester, desktop: true);

      expect(find.text('Birthday · Marie'), findsOneWidget);
      await tester.tap(find.text('Birthday · Marie'));

      expect(opened, ['m']);
    });

    testWidgets('the week shows the chip in the all-day strip, and it opens '
        'the contact', (tester) async {
      final opened = await _pump(
        tester,
        desktop: true,
        mode: CalendarMode.week,
      );

      expect(find.byType(CalendarDateChip), findsOneWidget);
      await tester.tap(find.text('Birthday · Marie Dupont'));

      expect(opened, ['m']);
    });
  });
}
