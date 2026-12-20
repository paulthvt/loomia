import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/people_ahead.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/date_row.dart';
import 'package:loomia/features/calendar/presentation/desktop_calendar.dart';
import 'package:loomia/features/calendar/presentation/event_page.dart';
import 'package:loomia/features/calendar/presentation/event_row.dart';
import 'package:loomia/features/calendar/presentation/month_grid.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_harness.dart';
import '../../auth/fake_auth_repository.dart';
import '../../contacts/fake_people_repository.dart';
import '../../tasks/fake_task_repository.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_event_repository.dart';

final _workshop = CalendarEvent(
  id: 'e1',
  title: 'Essential oils for sleep',
  startsAt: DateTime(2026, 10, 8, 19),
  endsAt: DateTime(2026, 10, 8, 21),
  place: 'Studio Lumière, Lyon',
);

final _training = CalendarEvent(
  id: 'e2',
  title: 'New member training',
  startsAt: DateTime(2026, 10, 8, 14),
  link: 'https://meet.google.com/abc',
);

Future<void> _pump(
  WidgetTester tester, {
  List<CalendarEvent> events = const [],
  AsyncValue<List<CalendarEvent>>? value,
  CalendarSelection? selection,
  Locale locale = const Locale('en'),
  Size size = const Size(390, 1000),
  ValueChanged<DateTime>? onSelect,
  ValueChanged<int>? onShift,
  VoidCallback? onToday,
  void Function(CalendarEvent event)? onOpen,
  ValueChanged<DateTime>? onAdd,
  ValueChanged<CalendarMode>? onMode,
  VoidCallback? onPickTitle,
  bool? desktop,
  DateTime? now,
  DateTime? today,
  Widget? accountAction,
  Widget? pane,
  PeopleAhead people = const PeopleAhead.none(),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: CalendarView(
        events: value ?? AsyncData(events),
        selection:
            selection ??
            (
              mode: CalendarMode.month,
              month: DateTime(2026, 10),
              day: DateTime(2026, 10, 8),
              from: DateTime(2026, 10, 8),
            ),
        today: today ?? DateTime(2026, 10, 7),
        onSelect: onSelect ?? (_) {},
        onShift: onShift ?? (_) {},
        onToday: onToday ?? () {},
        onOpen: onOpen ?? (_) {},
        onAdd: onAdd ?? (_) {},
        onAddTask: (_) {},
        onRetry: () {},
        tasks: const [],
        onToggleTask: (_) {},
        onOpenTask: (_) {},
        onMode: onMode,
        onPickTitle: onPickTitle,
        desktop: desktop ?? pane != null,
        now: now,
        accountAction: accountAction,
        pane: pane,
        people: people,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Starts the Calendar's selection at [start] instead of today.
class _Starting extends CalendarSelector {
  _Starting(this.start);

  final CalendarSelection start;

  @override
  CalendarSelection build() => start;
}

/// The bottom padding the shell gives a tab on a phone, for its floating bar.
const double _barRoom = AppSpacing.xxl * 2.5;

/// The view wired to the real selection, from [start].
Future<ProviderContainer> _pumpLive(
  WidgetTester tester,
  CalendarSelection start, {
  Size size = const Size(390, 844),
  bool desktop = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      calendarSelectionProvider.overrideWith(() => _Starting(start)),
      // Switching views saves the new one (#592).
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Consumer(
          builder: (context, ref, _) {
            final selector = ref.read(calendarSelectionProvider.notifier);
            return CalendarView(
              events: const AsyncData([]),
              selection: ref.watch(calendarSelectionProvider),
              today: DateTime(2026, 10, 7),
              onSelect: selector.select,
              onShift: selector.shift,
              onToday: selector.toToday,
              onMode: selector.setMode,
              onOpen: (_) {},
              onAdd: (_) {},
              onAddTask: (_) {},
              onRetry: () {},
              tasks: const [],
              onToggleTask: (_) {},
              onOpenTask: (_) {},
              desktop: desktop,
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('the month, its weeks from Sunday in English', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    expect(find.text('October'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Sun')).dx,
      lessThan(tester.getCenter(find.text('Mon')).dx),
    );
    expect(
      find.bySemanticsLabel('Sunday, September 27, nothing planned'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('in French, the weeks start on Monday', (tester) async {
    await _pump(tester, locale: const Locale('fr'));

    expect(find.text('octobre'), findsOneWidget);
    expect(
      tester.getCenter(find.text('lun.')).dx,
      lessThan(tester.getCenter(find.text('dim.')).dx),
    );
  });

  testWidgets('a day says how many events it has', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, events: [_workshop, _training]);

    expect(
      find.bySemanticsLabel('Thursday, October 8, 2 events'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a row says how many are invited, or were there', (tester) async {
    await _pump(
      tester,
      events: [
        CalendarEvent(
          id: 'e1',
          title: 'Essential oils for sleep',
          startsAt: DateTime(2026, 10, 8, 19),
          place: 'Studio Lumière',
          attendees: const [
            Attendee(personId: 'p1', came: false),
            Attendee(personId: 'p2', came: false),
          ],
        ),
        CalendarEvent(
          id: 'e2',
          title: 'Training',
          startsAt: DateTime(2026, 10, 8, 10),
          doneAt: DateTime(2026, 10, 8, 12),
          attendees: const [Attendee(personId: 'p1', came: true)],
        ),
      ],
    );

    expect(find.text('Studio Lumière · 2 invited'), findsOneWidget);
    expect(find.text('1 was there'), findsOneWidget);
  });

  testWidgets('tapping a day selects it', (tester) async {
    DateTime? selected;
    await _pump(tester, onSelect: (day) => selected = day);

    await tester.tap(find.text('14'));

    expect(selected, DateTime(2026, 10, 14));
  });

  testWidgets('the arrows change month, Today comes back', (tester) async {
    final shifts = <int>[];
    var backToToday = false;
    await _pump(tester, onShift: shifts.add, onToday: () => backToToday = true);

    await tester.tap(find.byTooltip('Next month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Today'));

    expect(shifts, [1, -1]);
    expect(backToToday, isTrue);
  });

  final week = (
    mode: CalendarMode.week,
    month: DateTime(2026, 10),
    day: DateTime(2026, 10, 8),
    from: DateTime(2026, 10, 8),
  );

  testWidgets('the switch asks for the other view', (tester) async {
    final modes = <CalendarMode>[];
    await _pump(tester, onMode: modes.add);

    await tester.tap(find.text('Week'));

    expect(modes, [CalendarMode.week]);
  });

  testWidgets('the title opens its picker, in one line beside the account', (
    tester,
  ) async {
    var picked = 0;
    await _pump(
      tester,
      size: const Size(390, 844),
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 9),
        day: DateTime(2026, 9),
        from: DateTime(2026, 9),
      ),
      onPickTitle: () => picked++,
      accountAction: IconButton(
        onPressed: () {},
        icon: const Icon(Icons.person_rounded),
      ),
    );

    await tester.tap(find.bySemanticsLabel('September 2026, choose a month'));
    expect(picked, 1);
    final title = find.text('September');
    expect(
      tester.getSize(title).height,
      tester.renderObject<RenderParagraph>(title).preferredLineHeight,
    );
  });

  testWidgets('week on a phone: the hour grid, no strip, no list', (
    tester,
  ) async {
    CalendarEvent? opened;
    await _pump(
      tester,
      selection: week,
      today: DateTime(2026, 10, 8),
      events: [_workshop, _training],
      onOpen: (event) => opened = event,
    );

    // From Sunday in English: October 4 to 10.
    expect(find.text('Oct 4–10'), findsOneWidget);
    expect(find.byType(WeekGrid), findsOneWidget);
    expect(tester.widget<WeekGrid>(find.byType(WeekGrid)).days, hasLength(7));
    expect(find.byType(MonthGrid), findsNothing);
    expect(find.byType(DayCell), findsNothing);
    expect(find.byType(DaySection), findsNothing);
    expect(find.text('Nothing planned'), findsNothing);
    // Today's column, the selected one, is the wide one.
    Finder header(String day) => find.bySemanticsLabel(RegExp('^$day'));
    // A quarter of the width, the six others sharing the rest (#624).
    expect(
      tester.getSize(header('Thursday, October 8')).width,
      moreOrLessEquals(2 * tester.getSize(header('Monday, October 5')).width),
    );
    await tester.tap(
      find.bySemanticsLabel(RegExp('^Essential oils for sleep, ')),
    );
    expect(opened, _workshop);
  });

  final threeDays = (
    mode: CalendarMode.threeDays,
    month: DateTime(2026, 10),
    day: DateTime(2026, 10, 21),
    from: DateTime(2026, 10, 21),
  );

  testWidgets('the switch has Month, 3 days and Week on a phone, two on '
      'desktop', (tester) async {
    final modes = <CalendarMode>[];
    await _pump(tester, onMode: modes.add);
    for (final label in ['Month', '3 days', 'Week']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('3 days'));
    expect(modes, [CalendarMode.threeDays]);

    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: threeDays,
    );
    expect(find.text('3 days'), findsNothing);
    expect(
      tester
          .widget<SegmentedButton<CalendarMode>>(
            find.byType(SegmentedButton<CalendarMode>),
          )
          .selected,
      {CalendarMode.week},
    );
  });

  testWidgets('3 days: three columns from the selected day; arrows move 3 '
      'days', (tester) async {
    await _pumpLive(tester, threeDays);

    expect(find.text('Oct 21–23'), findsOneWidget);
    expect(find.bySemanticsLabel('Oct 21–23, choose a day'), findsOneWidget);
    expect(tester.widget<WeekGrid>(find.byType(WeekGrid)).days, [
      DateTime(2026, 10, 21),
      DateTime(2026, 10, 22),
      DateTime(2026, 10, 23),
    ]);
    expect(find.byType(DayCell), findsNothing);

    await tester.tap(find.byTooltip('Next 3 days'));
    await tester.pumpAndSettle();
    expect(find.text('Oct 24–26'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous 3 days'));
    await tester.pumpAndSettle();
    expect(find.text('Oct 21–23'), findsOneWidget);
  });

  testWidgets('desktop in 3 days: the arrows turn the week', (tester) async {
    final container = await _pumpLive(
      tester,
      threeDays,
      size: const Size(1440, 900),
      desktop: true,
    );

    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();

    expect(find.text('Oct 25–31'), findsOneWidget);
    expect(container.read(calendarSelectionProvider).mode, CalendarMode.week);
  });

  testWidgets('3 days and the week: the last hour scrolls clear of the '
      'floating bar, the grid down to the screen edge (#624)', (tester) async {
    // The room the shell leaves under a tab for its floating bar.
    tester.view.padding = const FakeViewPadding(bottom: _barRoom);
    for (final shown in [threeDays, week]) {
      await _pumpLive(tester, shown);
      final grid = find.byType(WeekGrid);
      final hours = tester
          .state<ScrollableState>(
            find.descendant(of: grid, matching: find.byType(Scrollable)).last,
          )
          .position;

      // 8:00 to 22:00 at 52 an hour, and the bar's room.
      expect(
        hours.maxScrollExtent,
        moreOrLessEquals(14 * 52 + _barRoom - hours.viewportDimension),
        reason: '${shown.mode}',
      );
      expect(
        tester.getBottomLeft(grid).dy,
        moreOrLessEquals(tester.view.physicalSize.height),
        reason: '${shown.mode}',
      );
    }
  });

  testWidgets('desktop in 3 days shows the week', (tester) async {
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: threeDays,
    );

    expect(find.text('Oct 18–24'), findsOneWidget);
    expect(tester.widget<WeekGrid>(find.byType(WeekGrid)).days, hasLength(7));
    expect(find.byTooltip('Next week'), findsOneWidget);
  });

  testWidgets('week view: the arrows say week, and the title the week', (
    tester,
  ) async {
    final shifts = <int>[];
    var picked = false;
    await _pump(
      tester,
      selection: week,
      onShift: shifts.add,
      onPickTitle: () => picked = true,
    );

    await tester.tap(find.byTooltip('Next week'));
    await tester.tap(find.byTooltip('Previous week'));
    await tester.tap(find.bySemanticsLabel('Oct 4–10, choose a week'));

    expect(shifts, [1, -1]);
    expect(picked, isTrue);
  });

  testWidgets('week view in French: from Monday, its own date order', (
    tester,
  ) async {
    await _pump(tester, selection: week, locale: const Locale('fr'));

    expect(find.text('5–11 oct.'), findsOneWidget);
    // Two-line headings (#624): "lun." over "5".
    expect(
      tester.getCenter(find.text('lun.')).dx,
      lessThan(tester.getCenter(find.text('dim.')).dx),
    );
    expect(
      tester.getCenter(find.text('5')).dy,
      greaterThan(tester.getCenter(find.text('lun.')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('week view on a phone: the grid runs edge to edge (#624)', (
    tester,
  ) async {
    await _pump(tester, selection: week);

    final grid = tester.getRect(find.byType(WeekGrid));
    expect(grid.left, 0);
    expect(
      grid.right,
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
    );
    // Flush under the hero, its rounded corners show the grid's colour,
    // not the canvas.
    final behind = tester.widget<ColoredBox>(
      find
          .ancestor(
            of: find.byType(HeroPanel),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(
      behind.color,
      LoomiaColors.of(tester.element(find.byType(WeekGrid))).surfaceDefault,
    );
  });

  testWidgets('week view on desktop: an hour grid filling the window', (
    tester,
  ) async {
    CalendarEvent? opened;
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: week,
      events: [_workshop, _training],
      onOpen: (event) => opened = event,
    );

    expect(find.byType(WeekGrid), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(tester.getSize(find.byType(WeekGrid)).width, greaterThan(1300));
    expect(tester.getBottomLeft(find.byType(WeekGrid)).dy, greaterThan(850));
    // Hours down the side, 8 AM to 9 PM labelled.
    expect(find.text('8:00 AM'), findsOneWidget);
    expect(find.text('9:00 PM'), findsOneWidget);
    // Placed by start, sized by length: the 2-hour workshop at 7 PM is five
    // hours below the training at 2 PM, which lasts its one default hour.
    Rect card(String title) => tester.getRect(
      find
          .ancestor(of: find.text(title), matching: find.byType(Positioned))
          .first,
    );
    final training = card('New member training');
    final workshop = card('Essential oils for sleep');
    final hour = training.height + 2;
    expect(workshop.top - training.top, moreOrLessEquals(5 * hour));
    expect(workshop.height, moreOrLessEquals(2 * hour - 2));

    await tester.tap(find.text('Essential oils for sleep'));
    expect(opened, _workshop);
  });

  testWidgets('week grid: overlapping events side by side, a short one on '
      'one line, an early one stretches the hours', (tester) async {
    DateTime at(int hour, int minute) => DateTime(2026, 10, 8, hour, minute);
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: week,
      events: [
        CalendarEvent(
          id: 'a',
          title: 'Product evening',
          startsAt: at(19, 0),
          endsAt: at(20, 0),
        ),
        CalendarEvent(
          id: 'b',
          title: 'Call Sophie',
          startsAt: at(19, 30),
          endsAt: at(20, 30),
        ),
        CalendarEvent(
          id: 'c',
          title: 'Team check-in',
          startsAt: at(14, 0),
          endsAt: at(14, 30),
        ),
        CalendarEvent(id: 'd', title: 'Early run', startsAt: at(6, 30)),
      ],
    );

    final a = tester.getRect(find.text('Product evening'));
    final b = tester.getRect(find.text('Call Sophie'));
    expect(b.left, greaterThan(a.right));
    expect(find.text('2:00 PM · Team check-in'), findsOneWidget);
    expect(find.text('6:00 AM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("week grid: today's column has the now line", (tester) async {
    final primary = AppTheme.light.colorScheme.primary;
    Finder line() => find.byWidgetPredicate(
      (widget) => widget is ColoredBox && widget.color == primary,
    );
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: week,
    );
    expect(line(), findsNothing);

    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: week,
      now: DateTime(2026, 10, 7, 12, 30),
    );
    expect(line(), findsOneWidget);
  });

  testWidgets('week grid: a day opens its popover', (tester) async {
    DateTime? selected;
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      selection: week,
      events: [_workshop],
      onSelect: (day) => selected = day,
    );

    await tester.tap(find.bySemanticsLabel(RegExp('^Saturday, October 10')));
    await tester.pumpAndSettle();
    expect(selected, DateTime(2026, 10, 10));
    expect(find.text('Saturday, October 10'), findsOneWidget);
    expect(find.text('Nothing planned'), findsOneWidget);
  });

  testWidgets("the selected day's events, earliest first, open on tap", (
    tester,
  ) async {
    CalendarEvent? opened;
    await _pump(
      tester,
      events: [_workshop, _training],
      onOpen: (event) => opened = event,
    );

    expect(find.text('Thursday, October 8'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('New member training')).dy,
      lessThan(tester.getTopLeft(find.text('Essential oils for sleep')).dy),
    );
    expect(find.text('7:00 PM'), findsOneWidget);
    expect(find.text('9:00 PM'), findsOneWidget);
    expect(find.text('Studio Lumière, Lyon'), findsOneWidget);
    // A link and no place.
    expect(find.text('Online'), findsOneWidget);

    await tester.tap(find.text('Essential oils for sleep'));
    expect(opened, _workshop);
  });

  testWidgets('an empty day says so; Add adds on it', (tester) async {
    final added = <DateTime>[];
    await _pump(
      tester,
      events: [_workshop],
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 10),
        day: DateTime(2026, 10, 9),
        from: DateTime(2026, 10, 9),
      ),
      onAdd: added.add,
    );

    expect(find.text('Nothing planned'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Event'));
    await tester.pumpAndSettle();

    expect(added, [DateTime(2026, 10, 9)]);
  });

  testWidgets('a failed load says so', (tester) async {
    await _pump(
      tester,
      value: AsyncError(Exception('offline'), StackTrace.empty),
    );

    expect(find.text("Couldn't load your calendar."), findsOneWidget);
  });

  testWidgets('desktop: the grid, and the pane beside it', (tester) async {
    await _pump(tester, size: const Size(1440, 900), pane: const Text('pane'));

    expect(find.text('pane'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(
      tester.getCenter(find.text('October')).dx,
      lessThan(tester.getCenter(find.text('pane')).dx),
    );
  });

  testWidgets('desktop: the month fills the window, its events in the days', (
    tester,
  ) async {
    CalendarEvent? opened;
    await _pump(
      tester,
      // The test font's wide glyphs wrap both titles: a day under the hero
      // band needs a little more than 900 to hold the two.
      size: const Size(1440, 960),
      desktop: true,
      events: [_workshop, _training],
      onOpen: (event) => opened = event,
    );

    expect(find.byType(DesktopMonth), findsOneWidget);
    expect(find.byType(MonthGrid), findsNothing);
    expect(tester.getSize(find.byType(DesktopMonth)).width, greaterThan(1300));
    expect(
      tester.getBottomLeft(find.byType(DesktopMonth)).dy,
      greaterThan(960 - 50),
    );
    // One header row: the switch beside the title.
    expect(
      tester.getCenter(find.text('Month')).dy,
      moreOrLessEquals(tester.getCenter(find.text('October')).dy, epsilon: 2),
    );
    expect(find.byType(MonthEventChip), findsNWidgets(2));
    expect(find.text('7:00 PM'), findsOneWidget);

    await tester.tap(find.text('Essential oils for sleep'));
    expect(opened, _workshop);
  });

  testWidgets('desktop month: what does not fit says how many more', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      events: [
        for (var hour = 9; hour < 15; hour++)
          CalendarEvent(
            id: 'e$hour',
            title: 'Call $hour',
            startsAt: DateTime(2026, 10, 15, hour),
          ),
      ],
    );

    final shown = tester.widgetList(find.byType(MonthEventChip)).length;
    expect(shown, inInclusiveRange(1, 5));
    expect(find.text('+${6 - shown} more'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop month: a day opens its popover; Escape, Add and an '
      'event close it', (tester) async {
    DateTime? selected;
    DateTime? added;
    CalendarEvent? opened;
    await _pump(
      tester,
      size: const Size(1440, 900),
      desktop: true,
      events: [_workshop, _training],
      onSelect: (day) => selected = day,
      onAdd: (day) => added = day,
      onOpen: (event) => opened = event,
    );

    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(selected, DateTime(2026, 10, 8));
    // Under the day: its heading, its events as rows.
    expect(
      tester.getTopLeft(find.text('Thursday, October 8')).dy,
      greaterThan(tester.getBottomLeft(find.text('8')).dy),
    );
    expect(find.byType(EventRow), findsNWidgets(2));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EventRow), findsNothing);

    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    // Add asks Event or Task first, as on mobile.
    await tester.tap(find.text('Event'));
    await tester.pumpAndSettle();
    expect(added, DateTime(2026, 10, 8));
    expect(find.byType(EventRow), findsNothing);

    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EventRow).first);
    await tester.pumpAndSettle();
    expect(opened, _training);
    expect(find.byType(EventRow), findsNothing);
  });

  testWidgets('the ink of a day centres on its number', (tester) async {
    await _pump(tester, events: [_workshop]);

    final day = find.ancestor(
      of: find.text('8'),
      matching: find.byType(InkWell),
    );
    expect(tester.getCenter(day), tester.getCenter(find.text('8')));
  });

  testWidgets('in the app: deleting a contact updates the count', (
    tester,
  ) async {
    final day = today();
    final startsAt = DateTime(day.year, day.month, day.day, 19);
    final events = FakeEventRepository([
      CalendarEvent(
        id: 'e1',
        title: 'Workshop',
        startsAt: startsAt,
        attendees: const [
          Attendee(personId: 'p1', came: false),
          Attendee(personId: 'p2', came: false),
        ],
      ),
    ]);
    Person person(String id, String name) => Person(
      id: id,
      name: name,
      stage: Stage.prospect,
      stageSince: DateTime.utc(2026, 9),
    );
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
      people: FakePeopleRepository([
        person('p1', 'Claire Moreau'),
        person('p2', 'Sarah Lemaire'),
      ]),
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    expect(find.text('2 invited'), findsOneWidget);

    // The database removes her from the event as it deletes her.
    events.store[0] = CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: startsAt,
      attendees: const [Attendee(personId: 'p1', came: false)],
    );
    await container.read(peopleProvider('p@example.com').notifier).remove([
      'p2',
    ]);
    await tester.pumpAndSettle();

    expect(find.text('1 invited'), findsOneWidget);
  });

  testWidgets('in the app: dates show while workflows load or fail (#670)', (
    tester,
  ) async {
    final now = today();
    final workflows = FakeWorkflowRepository()..gate = Completer<void>();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      workflows: workflows,
      people: FakePeopleRepository([
        Person(
          id: 'p1',
          name: 'Claire Moreau',
          stage: Stage.customer,
          stageSince: DateTime.utc(2026),
          dates: [
            PersonDate(
              id: 'd1',
              kind: DateKind.birthday,
              month: now.month,
              day: now.day,
              remindAhead: 0,
              updatedAt: '',
            ),
          ],
        ),
      ]),
      settle: false,
    );
    container.read(routerProvider).go(Routes.calendar);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CalendarDateRow), findsOneWidget);

    workflows.failWith = Exception('offline');
    workflows.gate!.complete();
    await tester.pumpAndSettle();
    expect(container.read(workflowsProvider('p@example.com')).hasError, isTrue);
    expect(find.byType(CalendarDateRow), findsOneWidget);
  });

  testWidgets('in the app: the month follows the finger, then turns', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final grids = find.byType(MonthGrid);
    final left = tester.getTopLeft(grids).dx;

    // Held mid-drag: the month moved with the finger, the next one beside it.
    final gesture = await tester.startGesture(tester.getCenter(grids));
    await gesture.moveBy(const Offset(-20, 0));
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump();
    expect(grids, findsNWidgets(2));
    // The first pixels go to telling a sideways drag from a scroll.
    expect(tester.getTopLeft(grids.first).dx, lessThan(left - 60));
    expect(tester.getTopLeft(grids.last).dx, greaterThan(left));

    // Released short of halfway, slowly: it springs back.
    await tester.pump(const Duration(seconds: 1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(grids, findsOneWidget);
    expect(tester.getTopLeft(grids).dx, left);
    expect(container.read(calendarSelectionProvider).month, month);

    // Past halfway: the next month.
    await tester.drag(grids, const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(grids, findsOneWidget);
    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );
  });

  testWidgets('in the app: two quick swipes turn two months', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final grids = find.byType(MonthGrid);

    // The second starts while the first is still turning.
    // From the same spot: the page under it is still sliding out.
    final from = tester.getCenter(grids);
    await tester.flingFrom(from, const Offset(-150, 0), 1500);
    // A few frames of the turn, as a finger coming back 80 ms later sees.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.flingFrom(from, const Offset(-150, 0), 1500);
    await tester.pumpAndSettle();

    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 2),
    );
  });

  testWidgets('in the app: a swipe that starts between two rows still turns', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    Offset at(String day) => tester.getCenter(
      find.descendant(of: find.byType(MonthGrid), matching: find.text(day)),
    );

    // Halfway down from the 9th to the 16th: below one day's circle, above
    // the next one's.
    await tester.flingFrom(
      Offset.lerp(at('9'), at('16'), 0.5)!,
      const Offset(-150, 0),
      1500,
    );
    await tester.pumpAndSettle();

    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );
  });

  testWidgets('in the app: a short, unhurried swipe still turns', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final grids = find.byType(MonthGrid);

    // A third of the width at ~200 px/s: a thumb's flick, not a fling.
    await tester.timedDrag(
      grids,
      const Offset(-130, 0),
      const Duration(milliseconds: 650),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );

    // A nudge springs back.
    await tester.timedDrag(
      grids,
      const Offset(40, 0),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );
  });

  testWidgets('in the app: a swipe that starts leaning down still turns', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;

    // A thumb's arc: the first pixels go down as much as sideways.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MonthGrid)),
    );
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-4, 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-25, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );
  });

  testWidgets('in the app: a swipe that starts going down still turns, and '
      'pulls nothing', (tester) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final loads = events.calls.where((call) => call == 'list()').length;

    // A curved thumb: 24 px down before 6 px sideways, then sideways.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MonthGrid)),
    );
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(const Offset(-2, 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-25, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(month.year, month.month + 1),
    );
    expect(events.calls.where((call) => call == 'list()').length, loads);
  });

  testWidgets('in the app: the month stays put; the list below scrolls and '
      'pulls to refresh', (tester) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final grids = find.byType(MonthGrid);
    final top = tester.getTopLeft(grids).dy;
    final loads = events.calls.where((call) => call == 'list()').length;

    await tester.drag(grids, const Offset(6, 300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(grids).dy, top);
    expect(container.read(calendarSelectionProvider).month, month);
    expect(events.calls.where((call) => call == 'list()').length, loads);

    await tester.fling(find.byType(DaySection), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(grids).dy, top);
    expect(events.calls.where((call) => call == 'list()').length, loads + 1);
  });

  testWidgets('in the app, on its side: a vertical drag on the month scrolls '
      'the page', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(844, 390));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final month = container.read(calendarSelectionProvider).month;
    final grids = find.byType(MonthGrid);
    final top = tester.getTopLeft(grids).dy;

    await tester.drag(grids, const Offset(6, -200));
    await tester.pump();

    expect(tester.getTopLeft(grids).dy, lessThan(top));
    await tester.pumpAndSettle();
    expect(container.read(calendarSelectionProvider).month, month);
  });

  testWidgets('in the app: week view swipes by the week, two quick ones too', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    final day = container.read(calendarSelectionProvider).day;

    // From the same spot: the page under it is still sliding out.
    final from = tester.getCenter(find.byType(WeekGrid));
    await tester.flingFrom(from, const Offset(-150, 0), 1500);
    // A few frames of the turn, as a finger coming back 80 ms later sees.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.flingFrom(from, const Offset(-150, 0), 1500);
    await tester.pumpAndSettle();

    final selection = container.read(calendarSelectionProvider);
    expect(selection.mode, CalendarMode.week);
    expect(selection.day, DateTime(day.year, day.month, day.day + 14));
  });

  testWidgets('in the app: the title jumps to a month', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final now = today();

    await tester.tap(find.text(DateFormat.LLLL('en').format(now)));
    await tester.pumpAndSettle();
    // A year of months; the arrows change the year.
    expect(find.text(DateFormat.MMM('en').format(now)), findsOneWidget);
    await tester.tap(find.byTooltip('Next year'));
    await tester.tap(find.byTooltip('Next year'));
    await tester.pumpAndSettle();
    expect(find.text('${now.year + 2}'), findsOneWidget);
    await tester.tap(find.text('Mar'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(
      container.read(calendarSelectionProvider).month,
      DateTime(now.year + 2, 3),
    );
  });

  testWidgets('in the app, desktop: the month picker stays narrow', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(1440, 900));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    await tester.tap(find.text(DateFormat.LLLL('en').format(today())));
    await tester.pumpAndSettle();

    final card = find
        .descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(Material),
        )
        .first;
    expect(tester.getSize(card).width, lessThan(400));
  });

  testWidgets('in the app, phone on its side: the month picker fits', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(844, 390));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    await tester.tap(find.text(DateFormat.LLLL('en').format(today())));
    await tester.pumpAndSettle();

    // No overflow; the months scroll and the last row is still reachable.
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Dec'),
      50,
      scrollable: find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Dec'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('in the app, desktop: a button reloads the events', (
    tester,
  ) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(1440, 900),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final loads = events.calls.where((call) => call == 'list()').length;

    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(events.calls.where((call) => call == 'list()').length, loads + 1);
  });

  testWidgets('in the app, desktop: no day pane; an event opens beside the '
      'calendar, a day closes it', (tester) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(1440, 900),
      events: events,
    );
    final router = container.read(routerProvider)..go(Routes.calendar);
    await tester.pumpAndSettle();
    final now = today();
    events.store.add(
      CalendarEvent(
        id: 'w1',
        title: 'Workshop this week',
        startsAt: DateTime(now.year, now.month, now.day, 19),
      ),
    );
    container.invalidate(eventsProvider('p@example.com'));
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();

    expect(find.byType(WeekGrid), findsOneWidget);
    expect(find.byType(EventPane), findsNothing);

    await tester.tap(find.text('Workshop this week'));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      Routes.eventLocation('w1'),
    );
    expect(find.byType(WeekGrid), findsOneWidget);
    expect(find.byType(EventPane), findsOneWidget);

    // A day gives the width back to the week, and opens its popover.
    await tester.tap(
      find
          .bySemanticsLabel(
            RegExp('^${DateFormat.MMMMEEEEd('en').format(now)}'),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      Routes.calendar,
    );
    expect(find.byType(EventPane), findsNothing);
    expect(find.byType(EventRow), findsOneWidget);
  });

  testWidgets('in the app: pulling down reloads the events', (tester) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    final loads = events.calls.where((call) => call == 'list()').length;

    await tester.fling(
      find.text('Nothing planned'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();

    expect(events.calls.where((call) => call == 'list()').length, loads + 1);
  });

  testWidgets('in the app: an event added today shows under today', (
    tester,
  ) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('New event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Event'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'Title'),
        matching: find.byType(TextFormField),
      ),
      'Workshop',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Workshop'), findsOneWidget);
    expect(events.store.single.day, today());
  });

  testWidgets('changing an event date selects that day', (tester) async {
    // The Calendar opens on the current month: the event is on its 15th.
    final now = DateTime.now();
    final day15 = DateTime(now.year, now.month, 15);
    final day20 = DateTime(now.year, now.month, 20);
    final event = CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: day15.add(const Duration(hours: 19)),
      endsAt: null,
      place: null,
      link: null,
      notes: null,
    );
    final events = FakeEventRepository([event]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    // Select the 15th (the event's day).
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();

    // Open the event from the day section.
    await tester.tap(find.text('Workshop'));
    await tester.pumpAndSettle();

    // Edit it.
    await tester.tap(find.byTooltip('Edit event'));
    await tester.pumpAndSettle();

    // Change the date to the 20th.
    await tester.tap(find.text(DateFormat('EEE, MMM d').format(day15)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Save.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Go back to the calendar.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // The selected day should now be the 20th, with the event listed.
    expect(find.text(DateFormat('EEEE, MMMM d').format(day20)), findsOneWidget);
    expect(find.text('Workshop'), findsOneWidget);
  });

  testWidgets('the day as a timeline: gaps between events, the now line', (
    tester,
  ) async {
    final oct21 = DateTime(2026, 10, 21);
    final events = [
      CalendarEvent(
        id: 'e1',
        title: 'Morning session',
        startsAt: DateTime(2026, 10, 21, 8),
        endsAt: DateTime(2026, 10, 21, 10),
      ),
      CalendarEvent(
        id: 'e2',
        title: 'Afternoon call',
        startsAt: DateTime(2026, 10, 21, 14, 30),
        endsAt: DateTime(2026, 10, 21, 15, 20),
      ),
      CalendarEvent(
        id: 'e3',
        title: 'Evening workshop',
        startsAt: DateTime(2026, 10, 21, 19),
        endsAt: DateTime(2026, 10, 21, 21),
      ),
    ];
    await _pump(
      tester,
      events: events,
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 10),
        day: oct21,
        from: oct21,
      ),
      now: DateTime(2026, 10, 21, 15, 20),
    );

    // Find the gaps and now line.
    expect(find.text('Free · 4 h 30'), findsOneWidget);
    expect(find.text('Free until 7:00 PM'), findsOneWidget);

    // Find the now row specifically (by key)
    final nowRow = find.byKey(const ValueKey('now'));
    expect(nowRow, findsOneWidget);
    expect(
      find.descendant(of: nowRow, matching: find.text('3:20 PM')),
      findsOneWidget,
    );

    // Check vertical order: gap1, afternoon event, now row, gap2, evening
    final gap1 = tester.getTopLeft(find.text('Free · 4 h 30'));
    final afternoon = tester.getTopLeft(find.text('Afternoon call'));
    final nowRowPos = tester.getTopLeft(nowRow);
    final gap2 = tester.getTopLeft(find.text('Free until 7:00 PM'));
    final evening = tester.getTopLeft(find.text('Evening workshop'));

    expect(gap1.dy, lessThan(afternoon.dy));
    expect(afternoon.dy, lessThan(nowRowPos.dy));
    expect(nowRowPos.dy, lessThan(gap2.dy));
    expect(gap2.dy, lessThan(evening.dy));
  });

  testWidgets('the gap after now says who is waiting, and opens them', (
    tester,
  ) async {
    final oct21 = DateTime(2026, 10, 21);
    final people = [
      Person(
        id: 'p1',
        name: 'Alice Smith',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026),
      ),
      Person(
        id: 'p2',
        name: 'Bob Jones',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026),
      ),
      Person(
        id: 'p3',
        name: 'Charlie Brown',
        stage: Stage.prospect,
        stageSince: DateTime.utc(2026),
      ),
    ];
    final about = [
      Task(
        id: 'r1',
        title: 'Follow up',
        note: null,
        dueOn: oct21,
        doneOn: null,
        createdAt: DateTime.utc(2026),
        personId: 'p1',
      ),
      Task(
        id: 'r2',
        title: 'Call',
        note: null,
        dueOn: oct21,
        doneOn: null,
        createdAt: DateTime.utc(2026),
        personId: 'p2',
      ),
      Task(
        id: 'r3',
        title: 'Meeting',
        note: null,
        dueOn: oct21,
        doneOn: null,
        createdAt: DateTime.utc(2026),
        personId: 'p3',
      ),
    ];
    final events = [
      CalendarEvent(
        id: 'e1',
        title: 'Morning session',
        startsAt: DateTime(2026, 10, 21, 8),
        endsAt: DateTime(2026, 10, 21, 10),
      ),
      CalendarEvent(
        id: 'e2',
        title: 'Evening workshop',
        startsAt: DateTime(2026, 10, 21, 19),
        endsAt: DateTime(2026, 10, 21, 21),
      ),
    ];
    await _pump(
      tester,
      events: events,
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 10),
        day: oct21,
        from: oct21,
      ),
      size: const Size(390, 844),
      today: oct21,
      now: DateTime(2026, 10, 21, 15, 20),
      people: PeopleAhead(
        people: people,
        workflows: const <Workflow>[],
        events: events,
        tasks: about,
        today: oct21,
      ),
    );

    // Should show "3 people to follow up" in the gap after now (finds 2: one
    // summary in People block, one button in gap).
    expect(find.text('3 people to follow up'), findsNWidgets(2));

    // Check button semantics (wrapped in Semantics with button: true)
    final peopleButtonSemantics = find.bySemanticsLabel(
      '3 people to follow up',
    );
    expect(peopleButtonSemantics, findsOneWidget);
    expect(
      tester.getSize(peopleButtonSemantics).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );

    // Before tapping, people are folded: show button visible, names not
    expect(find.text('Show'), findsOneWidget);
    expect(find.text('Alice Smith'), findsNothing);

    // Tap "3 people to follow up" (the button in the gap)
    await tester.tap(find.bySemanticsLabel('3 people to follow up'));
    await tester.pumpAndSettle();

    // Now a person's name should be visible (unfolded)
    expect(find.text('Alice Smith'), findsOneWidget);
  });

  testWidgets('another day: gaps, no now, no people', (tester) async {
    final oct22 = DateTime(2026, 10, 22);
    final events = [
      CalendarEvent(
        id: 'e1',
        title: 'Morning session',
        startsAt: DateTime(2026, 10, 22, 8),
        endsAt: DateTime(2026, 10, 22, 10),
      ),
      CalendarEvent(
        id: 'e2',
        title: 'Evening workshop',
        startsAt: DateTime(2026, 10, 22, 19),
        endsAt: DateTime(2026, 10, 22, 21),
      ),
    ];
    await _pump(
      tester,
      events: events,
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 10),
        day: oct22,
        from: oct22,
      ),
      now: DateTime(2026, 10, 21, 15, 20), // today is Oct 21, not 22
    );

    // Shows a gap but not "Free until" (not the untilOnly pattern).
    expect(find.textContaining('Free ·'), findsOneWidget);
    expect(find.textContaining('Free until'), findsNothing);
    expect(find.textContaining('to follow up'), findsNothing);

    // No now row on a different day
    expect(find.byKey(const ValueKey('now')), findsNothing);
  });

  testWidgets('the desktop popover keeps the plain list', (tester) async {
    final events = [
      CalendarEvent(
        id: 'e1',
        title: 'Morning session',
        startsAt: DateTime(2026, 10, 21, 8),
        endsAt: DateTime(2026, 10, 21, 10),
      ),
      CalendarEvent(
        id: 'e2',
        title: 'Evening workshop',
        startsAt: DateTime(2026, 10, 21, 19),
        endsAt: DateTime(2026, 10, 21, 21),
      ),
    ];
    await _pump(
      tester,
      size: const Size(1200, 800),
      desktop: true,
      events: events,
      selection: (
        mode: CalendarMode.month,
        month: DateTime(2026, 10),
        day: DateTime(2026, 10, 21),
        from: DateTime(2026, 10, 21),
      ),
      now: DateTime(2026, 10, 21, 15, 20),
    );

    // Open the day popover.
    await tester.tap(find.text('21'));
    await tester.pumpAndSettle();

    // The popover is open: events are shown (finds 2 because one is in the
    // day section below and one in the popover).
    expect(find.text('Morning session'), findsAtLeastNWidgets(1));
    expect(find.text('Evening workshop'), findsAtLeastNWidgets(1));

    // The popover should not show timeline gaps.
    expect(find.textContaining('Free ·'), findsNothing);
  });
  testWidgets('a day header opens its sheet; ticking a task there shows no '
      'Undo', (tester) async {
    final now = today();
    final tasks = FakeTaskRepository([
      Task(
        id: 't1',
        title: 'Call Léa',
        note: null,
        dueOn: now,
        doneOn: null,
        createdAt: DateTime(2026),
      ),
    ]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      tasks: tasks,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySemanticsLabel(
        RegExp('^${DateFormat.MMMMEEEEd('en').format(now)}'),
      ),
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Call Léa')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Mark "Call Léa" done'));
    await tester.pumpAndSettle();
    expect(tasks.store['t1']!.done, isTrue);
    expect(find.text('Undo'), findsNothing);
    // Crossed out in place: the sheet reads the latest view.
    expect(find.byTooltip('Mark "Call Léa" not done'), findsOneWidget);

    await tester.dragFrom(
      tester.getRect(sheet).topCenter + const Offset(0, 8),
      const Offset(0, 600),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('in the app: a swipe on the 3-day grid that starts leaning down '
      'turns the page; a vertical drag scrolls', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();
    final from = container.read(calendarSelectionProvider).from;

    // A thumb's arc: the first pixels go down as much as sideways.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(WeekGrid)),
    );
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-4, 5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-25, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final turned = DateTime(from.year, from.month, from.day + 3);
    expect(container.read(calendarSelectionProvider).from, turned);

    // Straight up or down: the hours scroll, the page stays.
    ScrollPosition hours() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(WeekGrid),
                matching: find.byType(Scrollable),
              )
              .last,
        )
        .position;
    final before = hours().pixels;
    final up = before < hours().maxScrollExtent;
    await tester.drag(find.byType(WeekGrid), Offset(0, up ? -150 : 150));
    await tester.pumpAndSettle();
    expect(hours().pixels, up ? greaterThan(before) : lessThan(before));
    expect(container.read(calendarSelectionProvider).from, turned);
  });

  testWidgets('in the app: the week grid pulls to refresh', (tester) async {
    final events = FakeEventRepository();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    Future<void> pull() async {
      await tester.fling(find.byType(WeekGrid), const Offset(0, 800), 1000);
      await tester.pumpAndSettle();
    }

    // Opened at now (#624): early in the day the hours are already at the
    // top and this pull refreshes too; later it only brings them up.
    await pull();
    final loads = events.calls.where((call) => call == 'list()').length;
    await pull();

    expect(events.calls.where((call) => call == 'list()').length, loads + 1);
  });

  testWidgets('in the app, on its side: the 3-day grid scrolls with the page', (
    tester,
  ) async {
    final container = await pumpLoomia(tester, size: const Size(844, 390));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.byType(WeekGrid)).dy;

    // Taller than the screen: from a point of it on screen.
    await tester.dragFrom(
      tester.getTopLeft(find.byType(WeekGrid)) + const Offset(200, 100),
      const Offset(6, -200),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.byType(WeekGrid)).dy, lessThan(top));
    expect(
      container.read(calendarSelectionProvider).mode,
      CalendarMode.threeDays,
    );
  });

  testWidgets('the title in 3 days opens the day picker; the picked day '
      'starts the page', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();
    final now = today();
    // Same month, well off the page.
    final picked = DateTime(
      now.year,
      now.month,
      now.day <= 14 ? now.day + 10 : now.day - 10,
    );

    await tester.tap(find.bySemanticsLabel(RegExp(r', choose a day$')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${picked.day}'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final selection = container.read(calendarSelectionProvider);
    expect(selection.mode, CalendarMode.threeDays);
    expect(selection.from, picked);
    expect(selection.day, picked);
  });

  testWidgets('a done task about someone stays on its day (#607)', (
    tester,
  ) async {
    final day = today();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 1400),
      people: FakePeopleRepository([
        Person(
          id: 'p1',
          name: 'Anna',
          stage: Stage.customer,
          stageSince: DateTime.utc(2026, 9),
        ),
      ]),
      tasks: FakeTaskRepository([
        Task(
          id: 't1',
          title: 'Send the guide',
          note: null,
          dueOn: day,
          doneOn: day,
          createdAt: DateTime.utc(2026, 11),
          personId: 'p1',
        ),
      ]),
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    expect(find.text('Send the guide'), findsOneWidget);
  });
}
