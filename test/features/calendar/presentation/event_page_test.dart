import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/contact_row.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/desktop_calendar.dart';
import 'package:loomia/features/calendar/presentation/event_page.dart';
import 'package:loomia/features/calendar/presentation/report_editor.dart';
import 'package:loomia/features/calendar/presentation/report_view.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/domain/shared_goals.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_harness.dart';
import '../../contacts/fake_people_repository.dart';
import '../../sharing/fake_sharing_repository.dart';
import '../../tasks/fake_task_repository.dart';
import '../../workflows/fake_event_workflow_repository.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_event_repository.dart';
import '../fake_follow_up_repository.dart';

final _workshop = CalendarEvent(
  id: 'e1',
  title: 'Essential oils for sleep',
  startsAt: DateTime(2026, 10, 8, 19),
  endsAt: DateTime(2026, 10, 8, 21),
  place: 'Studio Lumière, Lyon',
  link: 'https://meet.google.com/abc',
  notes: 'Bring the diffuser',
);

final _claire = Person(
  id: 'p1',
  name: 'Claire Moreau',
  stage: Stage.prospect,
  stageSince: DateTime.utc(2026, 9),
);
final _sarah = Person(
  id: 'p2',
  name: 'Sarah Lemaire',
  stage: Stage.customer,
  stageSince: DateTime.utc(2026, 9),
);

/// Today at 19:00, so the Calendar lists it as it opens.
CalendarEvent _tonight() {
  final day = today();
  return CalendarEvent(
    id: 'e1',
    title: 'Workshop',
    startsAt: DateTime(day.year, day.month, day.day, 19),
  );
}

Future<void> _pumpView(
  WidgetTester tester,
  CalendarEvent event, {
  List<EventPerson> people = const [],
  DateTime? now,
  VoidCallback? onAddPeople,
  void Function(Person)? onRemove,
  void Function(Person)? onGoing,
  void Function(Person)? onFollowedUp,
  void Function(Person)? onOpenPerson,
  VoidCallback? onMarkDone,
  void Function(String place)? onOpenPlace,
  void Function(Uri link)? onJoin,
  List<EventWorkflowStep> steps = const [],
  void Function(EventWorkflowStep, bool)? onTick,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: EventView(
          event: event,
          people: people,
          now: now ?? DateTime(2026, 10, 8, 18),
          onAddPeople: onAddPeople ?? () {},
          onRemove: onRemove ?? (_) {},
          onGoing: onGoing ?? (_) {},
          onFollowedUp: onFollowedUp ?? (_) {},
          onOpenPerson: onOpenPerson ?? (_) {},
          onMarkDone: onMarkDone ?? () {},
          onEdit: () {},
          onDelete: () {},
          onOpenPlace: onOpenPlace ?? (_) {},
          onJoin: onJoin ?? (_) {},
          steps: steps,
          onTick: onTick ?? (_, _) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// The status bar's own band, not a collapsed hero's frost.
bool scrimFrosted(WidgetTester tester) =>
    tester
        .widgetList<BackdropFilter>(
          find.descendant(
            of: find.byType(StatusBarScrim),
            matching: find.byType(BackdropFilter),
          ),
        )
        .length >
    tester
        .widgetList<BackdropFilter>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(BackdropFilter),
          ),
        )
        .length;

void main() {
  testWidgets('what, when, where, the link and the notes', (tester) async {
    String? place;
    Uri? joined;
    await _pumpView(
      tester,
      _workshop,
      onOpenPlace: (value) => place = value,
      onJoin: (value) => joined = value,
    );

    expect(find.text('Essential oils for sleep'), findsOneWidget);
    expect(
      find.text('Thursday, October 8 · 7:00 PM – 9:00 PM'),
      findsOneWidget,
    );
    expect(find.text('meet.google.com/abc'), findsOneWidget);
    expect(find.text('Bring the diffuser'), findsOneWidget);

    await tester.tap(find.text('Studio Lumière, Lyon'));
    await tester.tap(find.text('Join'));

    expect(place, 'Studio Lumière, Lyon');
    expect(joined, Uri.parse('https://meet.google.com/abc'));
  });

  testWidgets('event actions sit in the hero', (tester) async {
    await _pumpView(tester, _workshop);

    for (final tooltip in ['Edit event', 'Delete event']) {
      expect(
        find.descendant(
          of: find.byType(HeroPanel),
          matching: find.byTooltip(tooltip),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('no place, link or notes: only when', (tester) async {
    await _pumpView(
      tester,
      CalendarEvent(
        id: 'e2',
        title: 'Call',
        startsAt: DateTime(2026, 10, 8, 9),
      ),
    );

    expect(find.text('Thursday, October 8 · 9:00 AM'), findsOneWidget);
    expect(find.text('Join'), findsNothing);
    expect(find.byIcon(Icons.place_outlined), findsNothing);
    expect(find.byIcon(Icons.repeat_rounded), findsNothing);
  });

  testWidgets('an occurrence says how it repeats', (tester) async {
    await _pumpView(
      tester,
      CalendarEvent(
        id: 'e3',
        title: 'Team call',
        startsAt: DateTime(2026, 10, 13, 19),
        series: (
          id: 's1',
          everyWeeks: 1,
          firstOn: DateTime(2026, 10, 13),
          untilOn: DateTime(2026, 12, 15),
        ),
      ),
    );

    expect(
      find.text('Every week on Tuesday · until December 15'),
      findsOneWidget,
    );
  });

  testWidgets('before it starts: who is invited, add and remove', (
    tester,
  ) async {
    Person? removed;
    var adding = false;
    await _pumpView(
      tester,
      _workshop,
      people: [
        (person: _claire, attendee: const Attendee(personId: 'p1')),
        (person: _sarah, attendee: const Attendee(personId: 'p2')),
      ],
      onAddPeople: () => adding = true,
      onRemove: (person) => removed = person,
    );

    await tester.scrollUntilVisible(find.text('Sarah Lemaire'), 200);
    expect(find.text('Prospect · going'), findsOneWidget);
    expect(find.text('Customer · going'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Mark who was there'), findsNothing);

    await tester.tap(find.byTooltip('More for Claire Moreau'));
    await tester.pumpAndSettle();
    expect(find.text('Going'), findsNothing);
    expect(find.text('Followed up'), findsNothing);
    await tester.tap(find.text('Remove from the event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add people'));
    expect(removed, _claire);
    expect(adding, isTrue);
  });

  testWidgets('a group event: who is invited, going, followed up, and the '
      'menu for each', (tester) async {
    final invited = Attendee(
      personId: 'p1',
      going: false,
      invitedOn: DateTime(2026, 10, 1),
    );
    final followed = Attendee(
      personId: 'p2',
      going: false,
      invitedOn: DateTime(2026, 10, 1),
      followedUpOn: DateTime(2026, 10, 5),
    );
    final event = CalendarEvent(
      id: 'e1',
      title: 'Huiles et sommeil',
      startsAt: DateTime(2026, 10, 8, 19),
      attendees: [
        invited,
        followed,
        const Attendee(personId: 'p3'),
      ],
    );
    final marie = Person(
      id: 'p3',
      name: 'Marie Dupont',
      stage: Stage.customer,
      stageSince: DateTime.utc(2026, 9),
    );
    Person? going;
    Person? followedUp;
    await _pumpView(
      tester,
      event,
      people: [
        (person: _claire, attendee: invited),
        (person: marie, attendee: const Attendee(personId: 'p3')),
        (person: _sarah, attendee: followed),
      ],
      onGoing: (person) => going = person,
      onFollowedUp: (person) => followedUp = person,
    );

    await tester.scrollUntilVisible(find.text('Sarah Lemaire'), 200);
    expect(find.text('People · 3 · 1 going'), findsOneWidget);
    expect(find.text('Prospect · invited Oct 1'), findsOneWidget);
    expect(find.text('Customer · going'), findsOneWidget);
    expect(
      find.text('Customer · invited Oct 1 · followed up Oct 5'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('More for Claire Moreau'));
    await tester.pumpAndSettle();
    expect(find.text('Remove from the event'), findsOneWidget);
    await tester.tap(find.text('Going'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More for Sarah Lemaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Followed up'));
    await tester.pumpAndSettle();

    expect(going, _claire);
    expect(followedUp, _sarah);
  });

  testWidgets('once started: Mark who was there', (tester) async {
    var marking = false;
    final started = CalendarEvent(
      id: 'e1',
      title: 'Essential oils for sleep',
      startsAt: DateTime(2026, 10, 8, 19),
      attendees: const [Attendee(personId: 'p1', came: false)],
    );
    await _pumpView(
      tester,
      started,
      people: [(person: _claire, attendee: const Attendee(personId: 'p1'))],
      now: DateTime(2026, 10, 8, 19, 5),
      onMarkDone: () => marking = true,
    );

    await tester.tap(find.text('Mark who was there'));
    expect(marking, isTrue);
  });

  testWidgets('done: the banner, who was there, nothing to change', (
    tester,
  ) async {
    final done = CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: DateTime(2026, 10, 8, 19),
      doneAt: DateTime(2026, 10, 9),
      attendees: const [
        Attendee(personId: 'p1', came: true),
        Attendee(personId: 'p2', came: false),
      ],
    );
    await _pumpView(
      tester,
      done,
      people: [
        (person: _claire, attendee: const Attendee(personId: 'p1', came: true)),
        (person: _sarah, attendee: const Attendee(personId: 'p2')),
      ],
      now: DateTime(2026, 10, 9, 9),
    );

    expect(find.text('Done · 1 of 2 was there'), findsOneWidget);
    expect(find.text('Prospect · was there'), findsOneWidget);
    expect(find.text('Customer · missed it'), findsOneWidget);
    expect(find.text('Mark who was there'), findsNothing);
    expect(find.text('Add people'), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('mobile: opens from the day, edits, back to the month', (
    tester,
  ) async {
    final events = FakeEventRepository([_tonight()]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Workshop'));
    await tester.pumpAndSettle();
    expect(find.byType(EventPage), findsOneWidget);

    await tester.tap(find.byTooltip('Edit event'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(LabeledField, 'Title'),
        matching: find.byType(TextFormField),
      ),
      'Product evening',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Product evening'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarView), findsOneWidget);
    expect(find.text('Product evening'), findsOneWidget);
  });

  testWidgets('delete: confirmed, back on the month, never "not found"', (
    tester,
  ) async {
    final events = FakeEventRepository([_tonight()]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      events: events,
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workshop'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete event'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Workshop?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pump();
    expect(
      find.text("This event isn't in your calendar any more."),
      findsNothing,
    );
    await tester.pumpAndSettle();

    expect(find.byType(CalendarView), findsOneWidget);
    expect(find.text('Workshop'), findsNothing);
    expect(events.calls, contains('remove(e1)'));
    expect(
      find.text("This event isn't in your calendar any more."),
      findsNothing,
    );
  });

  group('an occurrence', () {
    /// A weekly call from tonight; returns the repository and the second
    /// occurrence's id.
    Future<(FakeEventRepository, String)> weekly() async {
      final events = FakeEventRepository();
      final day = today();
      await events.addSeries(
        (
          title: 'Team call',
          startsAt: DateTime(day.year, day.month, day.day, 19),
          endsAt: null,
          place: null,
          link: null,
          notes: null,
          eventWorkflowId: null,
        ),
        (everyWeeks: 1, untilOn: null),
        'Europe/Paris',
      );
      return (events, events.store[1].id);
    }

    testWidgets('delete asks once; This and following ends the series', (
      tester,
    ) async {
      final (events, id) = await weekly();
      final container = await pumpLoomia(
        tester,
        size: const Size(390, 844),
        events: events,
      );
      container.read(routerProvider).go(Routes.eventLocation(id));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete event'));
      await tester.pumpAndSettle();
      expect(find.text('Delete a repeating event'), findsOneWidget);
      await tester.tap(find.text('This and following events'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(events.calls, contains('endSeries($id)'));
      expect(events.calls, isNot(contains('remove($id)')));
      expect(find.text('Team call'), findsOneWidget);
      expect(events.store, hasLength(1));
    });

    testWidgets('delete, This event: that one only', (tester) async {
      final (events, id) = await weekly();
      final container = await pumpLoomia(
        tester,
        size: const Size(390, 844),
        events: events,
      );
      container.read(routerProvider).go(Routes.eventLocation(id));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete event'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(events.calls, contains('remove($id)'));
      expect(events.store.length, greaterThan(50));
    });

    testWidgets('add and remove people ask, then reach the following', (
      tester,
    ) async {
      final (events, id) = await weekly();
      final container = await pumpLoomia(
        tester,
        size: const Size(390, 1000),
        events: events,
        people: FakePeopleRepository([_claire, _sarah]),
      );
      container.read(routerProvider).go(Routes.eventLocation(id));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Add people'), 200);
      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claire Moreau'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add one person'));
      await tester.pumpAndSettle();
      expect(find.text('Change a repeating event'), findsOneWidget);
      await tester.tap(find.text('This and following events'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(events.calls, contains('setSeriesPeople($id:+p1-)'));

      await tester.tap(find.byTooltip('More for Claire Moreau'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from the event'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(events.calls, contains('uninvite($id:p1)'));
      expect(events.store[2].attendees.single.personId, 'p1');
    });
  });

  testWidgets('desktop: the event opens in the pane, the month stays', (
    tester,
  ) async {
    final container = await pumpLoomia(
      tester,
      size: const Size(1440, 900),
      events: FakeEventRepository([_tonight()]),
    );
    container.read(routerProvider).go(Routes.calendar);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Workshop'));
    await tester.pumpAndSettle();

    expect(find.byType(DesktopMonth), findsOneWidget);
    expect(find.byType(EventView), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('in the app: invite from the picker, then remove', (
    tester,
  ) async {
    final events = FakeEventRepository([_tonight()]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 1000),
      events: events,
      people: FakePeopleRepository([_claire, _sarah]),
    );
    container.read(routerProvider).go(Routes.eventLocation('e1'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Add people'), 200);
    await tester.tap(find.text('Add people'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claire Moreau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add one person'));
    await tester.pumpAndSettle();

    expect(events.calls, contains('invite(e1:p1)'));
    expect(find.text('Prospect · going'), findsOneWidget);

    await tester.tap(find.byTooltip('More for Claire Moreau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from the event'));
    await tester.pumpAndSettle();

    expect(events.calls, contains('uninvite(e1:p1)'));
    expect(find.text('Nobody invited yet.'), findsOneWidget);
  });

  testWidgets('in the app: who was there, then the banner', (tester) async {
    final started = DateTime.now().subtract(const Duration(hours: 1));
    final events = FakeEventRepository([
      CalendarEvent(
        id: 'e1',
        title: 'Workshop',
        startsAt: started,
        attendees: const [
          Attendee(personId: 'p1', came: false),
          Attendee(personId: 'p2', came: false),
        ],
      ),
    ]);
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 1000),
      events: events,
      people: FakePeopleRepository([_claire, _sarah]),
    );
    container.read(routerProvider).go(Routes.eventLocation('e1'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mark who was there'));
    await tester.pumpAndSettle();
    expect(find.text('Who was there?'), findsOneWidget);
    // Everyone starts ticked; Sarah missed it.
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Sarah Lemaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done · 1 was there'));
    await tester.pumpAndSettle();

    expect(events.calls, contains('close(e1:p1|next:)'));
    expect(find.text('Done · 1 of 2 was there'), findsOneWidget);
  });

  testWidgets('someone no longer in the book is not listed', (tester) async {
    final day = today();
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 1000),
      events: FakeEventRepository([
        CalendarEvent(
          id: 'e1',
          title: 'Workshop',
          startsAt: DateTime(day.year, day.month, day.day, 19),
          attendees: const [
            Attendee(personId: 'p1', came: false),
            Attendee(personId: 'gone', came: false),
          ],
        ),
      ]),
      people: FakePeopleRepository([_claire]),
    );
    container.read(routerProvider).go(Routes.eventLocation('e1'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Claire Moreau'), 200);
    expect(find.byType(ContactRow), findsOneWidget);
  });

  testWidgets('a link to an event that is gone says so', (tester) async {
    final container = await pumpLoomia(tester, size: const Size(390, 844));
    container.read(routerProvider).go(Routes.eventLocation('nope'));
    await tester.pumpAndSettle();

    expect(
      find.text("This event isn't in your calendar any more."),
      findsOneWidget,
    );
  });

  testWidgets('people load failed: error state, no Mark who was there', (
    tester,
  ) async {
    final started = DateTime.now().subtract(const Duration(hours: 1));
    final events = FakeEventRepository([
      CalendarEvent(
        id: 'e1',
        title: 'Workshop',
        startsAt: started,
        attendees: const [Attendee(personId: 'p1', came: false)],
      ),
    ]);
    final people = FakePeopleRepository([_claire]);
    people.failWith = PeopleFailure.network;
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 1000),
      events: events,
      people: people,
    );
    container.read(routerProvider).go(Routes.eventLocation('e1'));
    await tester.pumpAndSettle();

    expect(find.text("You're offline"), findsOneWidget);
    expect(find.text('Mark who was there'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the checklist: when each step is due, tick and untick', (
    tester,
  ) async {
    final ticks = <(String, bool)>[];
    final event = CalendarEvent(
      id: 'e1',
      title: 'Workshop',
      startsAt: DateTime(2026, 10, 8, 19),
      eventWorkflowId: 'workshop',
      stepsDone: {'thank': DateTime(2026, 10, 9)},
    );
    await _pumpView(
      tester,
      event,
      steps: const [
        EventWorkflowStep(
          id: 'remind',
          label: "Remind everyone it's tomorrow",
          days: -1,
        ),
        EventWorkflowStep(
          id: 'thank',
          label: 'Send a thank-you and the notes',
          days: 1,
        ),
      ],
      onTick: (step, done) => ticks.add((step.id, done)),
    );

    expect(find.text('Checklist'), findsOneWidget);
    expect(find.text('1 day before · Wednesday, October 7'), findsOneWidget);
    expect(find.text('1 day after · Friday, October 9'), findsOneWidget);

    await tester.tap(
      find.byTooltip('Mark "Remind everyone it\'s tomorrow" done'),
    );
    await tester.tap(
      find.byTooltip('Mark "Send a thank-you and the notes" not done'),
    );
    expect(ticks, [('remind', true), ('thank', false)]);
  });

  group('a checklist step opens Edit task (#607)', () {
    Future<FakeEventRepository> open(WidgetTester tester) async {
      final day = today();
      final events = FakeEventRepository([
        CalendarEvent(
          id: 'e1',
          title: 'Workshop',
          startsAt: DateTime(day.year, day.month, day.day + 3, 19),
          eventWorkflowId: 'workshop',
        ),
      ]);
      final container = await pumpLoomia(
        tester,
        size: const Size(390, 1400),
        events: events,
      );
      container.read(routerProvider).go(Routes.eventLocation('e1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Remind everyone it's tomorrow"));
      await tester.pumpAndSettle();
      expect(find.text('Edit task'), findsOneWidget);
      return events;
    }

    testWidgets('put off to tomorrow: saved, the row says so', (tester) async {
      final events = await open(tester);

      await tester.tap(find.text('Tomorrow'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final tomorrow = addDaysTo(today(), 1);
      expect(events.calls, contains('setStepOverride(e1:remind)'));
      expect(events.store.single.stepOverrides['remind'], (
        dueOn: tomorrow,
        label: null,
        skipped: false,
      ));
      expect(
        find.text(
          '1 day before · ${DateFormat.MMMMEEEEd('en').format(tomorrow)}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('skipped: off the checklist', (tester) async {
      final events = await open(tester);

      await tester.tap(find.text('Skip this step'));
      await tester.pumpAndSettle();
      expect(find.text('Skip this step for this event?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Skip'));
      await tester.pumpAndSettle();

      expect(events.store.single.stepOverrides['remind']?.skipped, isTrue);
      expect(find.text("Remind everyone it's tomorrow"), findsNothing);
      expect(find.text('Send a thank-you and the notes'), findsOneWidget);
    });
  });

  group('who was there', () {
    CalendarEvent workshop({String id = 'e1', DateTime? startsAt}) =>
        CalendarEvent(
          id: id,
          title: id == 'e1' ? 'Huiles et sommeil' : 'Essential oils for kids',
          startsAt:
              startsAt ?? DateTime.now().subtract(const Duration(hours: 1)),
          eventWorkflowId: 'workshop',
          attendees: id == 'e1'
              ? const [
                  Attendee(personId: 'p1', came: false),
                  Attendee(personId: 'p2', came: false),
                ]
              : const [],
        );

    Future<FakeEventRepository> open(
      WidgetTester tester, {
      List<CalendarEvent> more = const [],
      List<Person>? people,
      FakeWorkflowRepository? workflows,
    }) async {
      final events = FakeEventRepository([workshop(), ...more]);
      final book = FakePeopleRepository(people ?? [_claire, _sarah]);
      if (workflows != null) book.workflows = workflows.store;
      final container = await pumpLoomia(
        tester,
        size: const Size(390, 1400),
        events: events,
        people: book,
        workflows: workflows,
      );
      container.read(routerProvider).go(Routes.eventLocation('e1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark who was there'));
      await tester.pumpAndSettle();
      return events;
    }

    testWidgets('a prospect who became a customer, with the registration '
        'order; a customer with nothing', (tester) async {
      final events = await open(tester);

      expect(find.text('Became a customer?'), findsOneWidget);
      expect(find.text('Order (optional)'), findsOneWidget);
      await tester.tap(find.text('Became a customer?'));
      await tester.pumpAndSettle();
      expect(find.text('Starts New customer'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Registration order'),
        '120',
      );
      await tester.tap(find.text('Done · 2 were there'));
      await tester.pumpAndSettle();

      expect(events.closedThere, [
        (
          personId: 'p1',
          customer: true,
          amount: 120.0,
          text: 'Registration order',
        ),
        (personId: 'p2', customer: false, amount: null, text: null),
      ]);
      expect(find.text('Who was there?'), findsNothing);
    });

    testWidgets('an amount that is not one is refused', (tester) async {
      final events = await open(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Order (optional)'),
        'abc',
      );
      await tester.tap(find.text('Done · 2 were there'));
      await tester.pumpAndSettle();

      expect(
        find.text('Use a number above 0, like 100 or 99.5.'),
        findsOneWidget,
      );
      expect(events.calls.where((c) => c.startsWith('close(')), isEmpty);
    });

    testWidgets('someone who missed it: invited to the next one, on by '
        'default', (tester) async {
      final events = await open(
        tester,
        more: [
          workshop(
            id: 'e2',
            startsAt: DateTime.now().add(const Duration(days: 20)),
          ),
        ],
      );

      await tester.tap(find.widgetWithText(CheckboxListTile, 'Sarah Lemaire'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Invite to Essential oils for kids'),
        findsOneWidget,
      );
      await tester.tap(find.text('Done · 1 was there'));
      await tester.pumpAndSettle();

      expect(events.calls, contains('close(e1:p1|next:p2)'));
      expect(
        events.store.firstWhere((e) => e.id == 'e2').attendees.single.personId,
        'p2',
      );
    });

    testWidgets('someone on the step this event was for: where they go next', (
      tester,
    ) async {
      final workflows = FakeWorkflowRepository([
        ...FakeWorkflowRepository.samples(),
        Workflow(
          id: 'invite',
          stage: Stage.customer,
          name: 'New customer',
          isDefault: false,
          steps: const [
            WorkflowStep(
              id: 'book',
              position: 1,
              label: 'Book the workshop',
              days: 0,
              eventWorkflowId: 'workshop',
            ),
            WorkflowStep(
              id: 'access',
              position: 2,
              label: 'Give VIP access',
              days: 0,
            ),
          ],
        ),
      ]);
      await open(
        tester,
        workflows: workflows,
        people: [
          _claire,
          Person(
            id: 'p2',
            name: 'Sarah Lemaire',
            stage: Stage.customer,
            stageSince: DateTime.utc(2026, 9),
            place: (workflowId: 'invite', atPosition: 1, lastTick: today()),
          ),
        ],
      );

      expect(
        find.text('Continues New customer → Give VIP access'),
        findsOneWidget,
      );
    });
  });

  group('a report', () {
    final mentorat = EventWorkflow(
      id: 'mentorat',
      name: 'Mentoring',
      steps: const [],
      isGroup: false,
      reportFields: const [
        'Topics covered',
        'Actions done, in progress and planned',
        'Issues encountered',
        'Next steps',
        'Other',
      ],
    );

    CalendarEvent call({
      String id = 'e1',
      DateTime? startsAt,
      String? type = 'mentorat',
      List<Attendee> attendees = const [Attendee(personId: 'p1')],
      DateTime? doneAt,
      List<ReportEntry>? report,
    }) {
      final day = today();
      return CalendarEvent(
        id: id,
        title: 'Mentoring Claire',
        startsAt: startsAt ?? DateTime(day.year, day.month, day.day, 19),
        notes: 'Ask about her kit',
        attendees: attendees,
        eventWorkflowId: type,
        doneAt: doneAt,
        report: report,
      );
    }

    /// Two weeks ago, done, with a report.
    CalendarEvent before() {
      final day = today();
      return call(
        id: 'e0',
        startsAt: DateTime(day.year, day.month, day.day - 14, 19),
        attendees: const [Attendee(personId: 'p1', came: true)],
        doneAt: DateTime(day.year, day.month, day.day - 14, 20),
        report: const [(label: 'Topics covered', text: 'Her first orders')],
      );
    }

    Future<FakeEventRepository> open(
      WidgetTester tester,
      List<CalendarEvent> list, {
      String id = 'e1',
      List<EventWorkflow>? types,
      List<Person>? people,
      Size size = const Size(390, 1600),
      Object? failWith,
      FakeTaskRepository? tasks,
      FakeFollowUpRepository? followUps,
      FakeSharingRepository? sharing,
    }) async {
      final events = FakeEventRepository(list)
        ..failWith = failWith
        ..failOnly = 'saveReport';
      final container = await pumpLoomia(
        tester,
        size: size,
        events: events,
        tasks: tasks,
        followUps: followUps,
        sharing: sharing,
        people: FakePeopleRepository(people ?? [_claire]),
        eventWorkflows: FakeEventWorkflowRepository(types ?? [mentorat]),
      );
      container.read(routerProvider).go(Routes.eventLocation(id));
      await tester.pumpAndSettle();
      return events;
    }

    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(TextField),
    );

    group('follow-ups', () {
      Task followUp(
        String id,
        String title, {
        String? eventId = 'e1',
        DateTime? doneOn,
        DateTime? dueOn,
      }) => Task(
        id: id,
        title: title,
        note: null,
        dueOn: dueOn ?? addDaysTo(today(), 1),
        doneOn: doneOn,
        createdAt: DateTime(2026, 11, 30),
        eventId: eventId,
      );

      Future<void> scrollTo(WidgetTester tester, Finder finder) async {
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }

      testWidgets('shows the follow-ups of this event only, with their day', (
        tester,
      ) async {
        final day = addDaysTo(today(), 2);
        await open(
          tester,
          [call()],
          tasks: FakeTaskRepository([
            followUp('t1', 'Send the guide', dueOn: day),
            followUp('t2', 'Call the supplier', doneOn: today()),
            followUp('t3', 'Another event', eventId: 'e9'),
            followUp('t4', 'Plain task', eventId: null),
          ]),
        );
        await scrollTo(tester, find.text('Add a to-do'));

        expect(find.text('To do'), findsOneWidget);
        expect(find.text('Send the guide'), findsOneWidget);
        expect(find.text('Call the supplier'), findsOneWidget);
        expect(find.text('Another event'), findsNothing);
        expect(find.text('Plain task'), findsNothing);
        expect(find.text(_day(day)), findsOneWidget);
      });

      testWidgets('no follow-ups block on a group event', (tester) async {
        await open(
          tester,
          [call(type: 'workshop')],
          types: [
            mentorat,
            EventWorkflow(
              id: 'workshop',
              name: 'Workshop',
              steps: const [],
              isGroup: true,
            ),
          ],
        );

        expect(find.text('To do'), findsNothing);
        expect(find.text('Add a to-do'), findsNothing);
      });

      testWidgets('follow-ups stay visible after the template is emptied', (
        tester,
      ) async {
        await open(
          tester,
          [call(type: 'coffee')],
          types: [
            EventWorkflow(
              id: 'coffee',
              name: 'Coffee',
              steps: const [],
              isGroup: false,
            ),
          ],
          tasks: FakeTaskRepository([followUp('t1', 'Send the guide')]),
        );
        await scrollTo(tester, find.text('Send the guide'));

        expect(find.text('Send the guide'), findsOneWidget);
        expect(find.text('Add a to-do'), findsOneWidget);
      });

      testWidgets('add opens the sheet on the day after the event', (
        tester,
      ) async {
        final tasks = FakeTaskRepository();
        final start = addDaysTo(today(), 3);
        await open(tester, [
          call(startsAt: DateTime(start.year, start.month, start.day, 19)),
        ], tasks: tasks);
        await scrollTo(tester, find.text('Add a to-do'));
        await tester.tap(find.text('Add a to-do'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(LabeledField, 'What'),
            matching: find.byType(TextFormField),
          ),
          'Send guide',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        final after = addDaysTo(start, 1);
        final written =
            '${after.year}-${after.month.toString().padLeft(2, '0')}-'
            '${after.day.toString().padLeft(2, '0')}';
        expect(
          tasks.calls,
          contains('add(Send guide, $written, event: e1, person: p1)'),
        );
        expect(find.text('Send guide'), findsOneWidget);
      });

      testWidgets('the default day counts from the local day of the event', (
        tester,
      ) async {
        final tasks = FakeTaskRepository();
        final start = addDaysTo(today(), 3);
        // Stored in UTC, as the server sends it: 00:30 local is the day
        // before in UTC east of Greenwich.
        final local = DateTime(start.year, start.month, start.day, 0, 30);
        await open(tester, [call(startsAt: local.toUtc())], tasks: tasks);
        await scrollTo(tester, find.text('Add a to-do'));
        await tester.tap(find.text('Add a to-do'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(LabeledField, 'What'),
            matching: find.byType(TextFormField),
          ),
          'Send guide',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        final after = addDaysTo(start, 1);
        final written =
            '${after.year}-${after.month.toString().padLeft(2, '0')}-'
            '${after.day.toString().padLeft(2, '0')}';
        expect(
          tasks.calls,
          contains('add(Send guide, $written, event: e1, person: p1)'),
        );
      });

      FakeSharingRepository connected({bool tasks = true}) =>
          FakeSharingRepository()
            ..sharedGoalsValue = SharedGoals(
              memberFirstName: 'Marie',
              items: {ShareItem.goals, if (tasks) ShareItem.tasks},
            );

      Future<void> openSheet(WidgetTester tester) async {
        await scrollTo(tester, find.text('Add a to-do'));
        await tester.tap(find.text('Add a to-do'));
        await tester.pumpAndSettle();
      }

      testWidgets('a linked attendee who gets tasks: For Marie in the sheet', (
        tester,
      ) async {
        await open(tester, [call()], sharing: connected());
        await openSheet(tester);

        expect(find.text('For me'), findsOneWidget);
        expect(find.text('For Marie'), findsOneWidget);
      });

      testWidgets('tasks off: no choice', (tester) async {
        await open(tester, [call()], sharing: connected(tasks: false));
        await openSheet(tester);

        expect(find.text('For me'), findsNothing);
      });

      testWidgets('two attendees: no choice', (tester) async {
        await open(
          tester,
          [
            call(
              attendees: const [
                Attendee(personId: 'p1'),
                Attendee(personId: 'p2'),
              ],
            ),
          ],
          people: [_claire, _sarah],
          sharing: connected(),
        );
        await openSheet(tester);

        expect(find.text('For me'), findsNothing);
      });

      testWidgets('a sent row: title, name and day, no ring; remove', (
        tester,
      ) async {
        final day = addDaysTo(today(), 2);
        final followUps = FakeFollowUpRepository([
          SentFollowUp(
            id: 's1',
            eventId: 'e1',
            title: 'Pick her kit',
            dueOn: day,
            name: 'Marie',
            sentAt: DateTime(2026, 11, 30, 18),
          ),
        ]);
        await open(tester, [call()], followUps: followUps);
        await scrollTo(tester, find.text('Pick her kit'));

        expect(find.text('Marie · ${_day(day)}'), findsOneWidget);
        expect(find.byTooltip('Mark "Pick her kit" done'), findsNothing);

        await tester.tap(find.byTooltip('Remove from this list'));
        await tester.pumpAndSettle();

        expect(followUps.calls, contains('remove(s1)'));
        expect(find.text('Pick her kit'), findsNothing);
      });

      testWidgets('a to-do from a one-person event is about her (#607)', (
        tester,
      ) async {
        final tasks = FakeTaskRepository();
        await open(tester, [call()], tasks: tasks);
        await scrollTo(tester, find.text('Add a to-do'));
        await tester.tap(find.text('Add a to-do'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.widgetWithText(LabeledField, 'About'),
            matching: find.text('Claire Moreau'),
          ),
          findsOneWidget,
        );
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(LabeledField, 'What'),
            matching: find.byType(TextFormField),
          ),
          'Send guide',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(tasks.calls.any((c) => c.contains('person: p1')), isTrue);
      });

      testWidgets('a to-do from a group event is about no one', (tester) async {
        final tasks = FakeTaskRepository();
        await open(
          tester,
          [
            call(
              attendees: const [
                Attendee(personId: 'p1'),
                Attendee(personId: 'p2'),
              ],
            ),
          ],
          people: [_claire, _sarah],
          tasks: tasks,
        );
        await scrollTo(tester, find.text('Add a to-do'));
        await tester.tap(find.text('Add a to-do'));
        await tester.pumpAndSettle();

        expect(find.text('No one'), findsOneWidget);
      });

      testWidgets('ticking on the event ticks the task', (tester) async {
        final tasks = FakeTaskRepository([followUp('t1', 'Send the guide')]);
        await open(tester, [call()], tasks: tasks);
        await scrollTo(tester, find.text('Send the guide'));

        await tester.tap(find.byTooltip('Mark "Send the guide" done'));
        await tester.pumpAndSettle();

        expect(tasks.calls.any((c) => c.startsWith('setDone(t1,')), isTrue);
        expect(tasks.store['t1']!.done, isTrue);
      });
    });

    testWidgets('prep notes, five fields, saved a second after typing', (
      tester,
    ) async {
      final events = await open(tester, [call()]);

      expect(find.text('Prep notes'), findsOneWidget);
      expect(find.text('Ask about her kit'), findsOneWidget);
      expect(find.text('Report'), findsOneWidget);
      for (final label in mentorat.reportFields) {
        expect(field(label), findsOneWidget);
      }

      await tester.enterText(field('Topics covered'), 'Her kit');
      await tester.pump(const Duration(milliseconds: 500));
      expect(events.calls, isNot(contains('saveReport(e1)')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(events.calls, contains('saveReport(e1)'));
      expect(events.store.last.report?.first, (
        label: 'Topics covered',
        text: 'Her kit',
      ));
      expect(find.text('Saved'), findsOneWidget);
      // The blank fields stay to fill in later.
      for (final label in mentorat.reportFields) {
        expect(field(label), findsOneWidget);
      }
    });

    testWidgets('a rotation to a phone keeps what is being typed (#664)', (
      tester,
    ) async {
      final events = await open(tester, [call()], size: const Size(700, 1600));

      await tester.enterText(field('Topics covered'), 'Her kit');
      await tester.pump(const Duration(milliseconds: 300));
      tester.view.physicalSize = const Size(390, 1600);
      await tester.pump();

      expect(find.byType(CustomScrollView), findsOneWidget);
      expect(find.text('Her kit'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        events.calls.where((call) => call == 'saveReport(e1)'),
        hasLength(1),
      );
      expect(events.store.last.report?.first.text, 'Her kit');
    });

    testWidgets('tablet scrolled, then a phone: the status bar frost goes', (
      tester,
    ) async {
      tester.view.padding = const FakeViewPadding(top: 47);
      await open(tester, [call()], size: const Size(700, 900));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(scrimFrosted(tester), isTrue);

      tester.view.physicalSize = const Size(390, 900);
      await tester.pumpAndSettle();
      expect(scrimFrosted(tester), isFalse);
    });

    testWidgets('leaving before the second is up still saves', (tester) async {
      final events = await open(tester, [call()]);

      await tester.enterText(field('Next steps'), 'Send the guide');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.byType(CalendarView), findsOneWidget);
      expect(events.calls, contains('saveReport(e1)'));
      expect(
        events.store.last.report
            ?.firstWhere((e) => e.label == 'Next steps')
            .text,
        'Send the guide',
      );
    });

    testWidgets('an older save landing last never wins', (tester) async {
      final events = await open(tester, [call()]);
      final first = Completer<void>();
      events.reportGates.add(first);

      await tester.enterText(field('Topics covered'), 'Her');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(field('Topics covered'), 'Her kit');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      // The first save is still out: nothing is saved yet.
      expect(find.text('Saved'), findsNothing);

      first.complete();
      await tester.pumpAndSettle();

      expect(
        events.calls.where((call) => call == 'saveReport(e1)'),
        hasLength(2),
      );
      expect(events.store.last.report?.first.text, 'Her kit');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('a failed save goes out again as the screen goes', (
      tester,
    ) async {
      final events = await open(tester, [
        call(),
      ], failWith: PeopleFailure.network);

      await tester.enterText(field('Next steps'), 'Send the guide');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Saved'), findsNothing);
      events.failWith = null;
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(
        events.store.last.report
            ?.firstWhere((e) => e.label == 'Next steps')
            .text,
        'Send the guide',
      );
    });

    /// [mentorat] with a step, whose tick reloads the events.
    final withStep = EventWorkflow(
      id: 'mentorat',
      name: 'Mentoring',
      steps: const [
        EventWorkflowStep(id: 'notes', label: 'Send the notes', days: 1),
      ],
      isGroup: false,
      reportFields: mentorat.reportFields,
    );

    testWidgets('typed, then a step ticked: the report still saves', (
      tester,
    ) async {
      final events = await open(tester, [call()], types: [withStep]);

      await tester.enterText(field('Topics covered'), 'Her kit');
      await tester.tap(find.byTooltip('Mark "Send the notes" done'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(events.calls, contains('tick(e1:notes)'));
      expect(tester.takeException(), isNull);
      expect(events.store.last.report?.first.text, 'Her kit');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('typed, a step ticked, then left: the edit still goes out', (
      tester,
    ) async {
      final events = await open(tester, [call()], types: [withStep]);

      await tester.enterText(field('Topics covered'), 'Her');
      await tester.tap(find.byTooltip('Mark "Send the notes" done'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Topics covered'), 'Her kit');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(events.store.last.report?.first.text, 'Her kit');
    });

    testWidgets('a save failing with anything else: no crash, saved on leave', (
      tester,
    ) async {
      final events = await open(tester, [call()], failWith: StateError('x'));

      await tester.enterText(field('Next steps'), 'Send the guide');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Saved'), findsNothing);
      events.failWith = null;
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(
        events.store.last.report
            ?.firstWhere((e) => e.label == 'Next steps')
            .text,
        'Send the guide',
      );
    });

    testWidgets('scrolled away and back, what was typed is still there', (
      tester,
    ) async {
      // Enough people that the report leaves the list as it scrolls; the
      // save fails, so only the field holds the text.
      final book = [
        for (var i = 0; i < 20; i++)
          Person(
            id: 'p$i',
            name: 'Person ${i.toString().padLeft(2, '0')}',
            stage: Stage.prospect,
            stageSince: DateTime.utc(2026, 9),
          ),
      ];
      final events = await open(
        tester,
        [
          call(attendees: [for (final p in book) Attendee(personId: p.id)]),
        ],
        people: book,
        size: const Size(390, 700),
        failWith: PeopleFailure.network,
      );

      await tester.enterText(field('Topics covered'), 'Her kit');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Person 19'),
        300,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      // Out of view: a lazy list would have let it go.
      expect(find.byType(ReportEditor), findsNothing);
      await tester.scrollUntilVisible(
        field('Topics covered'),
        -300,
        scrollable: list,
      );
      await tester.pumpAndSettle();

      expect(find.text('Her kit'), findsOneWidget);
      // The unsaved words go out again as the test tears the app down, with
      // no Scaffold left for a failure's snack bar.
      events.failWith = null;
    });

    testWidgets('a new type with more fields: its fields, no error', (
      tester,
    ) async {
      await open(
        tester,
        [call(type: 'short')],
        types: [
          mentorat,
          EventWorkflow(
            id: 'short',
            name: 'Short call',
            steps: const [],
            isGroup: false,
            reportFields: const ['Topics covered'],
          ),
        ],
      );
      expect(field('Other'), findsNothing);

      await tester.tap(find.byTooltip('Edit event'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mentoring'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final label in mentorat.reportFields) {
        expect(field(label), findsOneWidget);
      }
    });

    testWidgets('done: the fields can still be written', (tester) async {
      final day = today();
      final events = await open(tester, [
        call(
          attendees: const [Attendee(personId: 'p1', came: true)],
          doneAt: DateTime(day.year, day.month, day.day, 20),
        ),
      ]);

      await tester.enterText(field('Other'), 'Lovely call');
      await tester.pump(const Duration(seconds: 1));

      expect(events.calls, contains('saveReport(e1)'));
    });

    testWidgets('the previous report opens from its row', (tester) async {
      final events = await open(tester, [before(), call()]);

      expect(events.calls, contains('previousReport(mentorat:p1)'));
      await tester.tap(find.text('Previous report'));
      await tester.pumpAndSettle();

      expect(find.byType(ReportView), findsOneWidget);
      expect(find.text('Her first orders'), findsOneWidget);
    });

    testWidgets('no previous report: no row', (tester) async {
      await open(tester, [call()]);

      expect(find.text('Previous report'), findsNothing);
    });

    testWidgets('nobody invited: no previous report row', (tester) async {
      await open(tester, [before(), call(attendees: const [])]);

      expect(find.text('Previous report'), findsNothing);
    });

    testWidgets('a type without fields: no report', (tester) async {
      await open(
        tester,
        [call(type: 'plain')],
        types: [
          EventWorkflow(
            id: 'plain',
            name: 'Plain',
            steps: const [],
            isGroup: false,
          ),
        ],
      );
      expect(find.text('Report'), findsNothing);
      expect(find.text('Prep notes'), findsNothing);
      expect(find.text('Ask about her kit'), findsOneWidget);
    });

    testWidgets('a group type with fields: no report', (tester) async {
      await open(
        tester,
        [call(type: 'workshop')],
        types: [
          EventWorkflow(
            id: 'workshop',
            name: 'Workshop',
            steps: const [],
            reportFields: const ['Topics covered'],
          ),
        ],
      );
      expect(find.text('Report'), findsNothing);
      expect(find.text('Prep notes'), findsNothing);
    });

    testWidgets('delete warns when the report goes with it', (tester) async {
      await open(tester, [
        call(report: const [(label: 'Topics covered', text: 'Her kit')]),
      ]);

      await tester.tap(find.byTooltip('Delete event'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'It goes from your calendar, with the report you wrote. '
          'Nobody else is told.',
        ),
        findsOneWidget,
      );
    });

    group('on a repeating one', () {
      /// A weekly call from tonight; the third occurrence has a report.
      /// Returns the repository and the second occurrence's id.
      Future<(FakeEventRepository, String)> weekly() async {
        final events = FakeEventRepository();
        final day = today();
        await events.addSeries(
          (
            title: 'Team call',
            startsAt: DateTime(day.year, day.month, day.day, 19),
            endsAt: null,
            place: null,
            link: null,
            notes: null,
            eventWorkflowId: null,
          ),
          (everyWeeks: 1, untilOn: null),
          'Europe/Paris',
        );
        events.store[2] = events.store[2].withReport(const [
          (label: 'Topics covered', text: 'Her kit'),
        ]);
        return (events, events.store[1].id);
      }

      Future<void> openOccurrence(
        WidgetTester tester,
        FakeEventRepository events,
        String id,
      ) async {
        final container = await pumpLoomia(
          tester,
          size: const Size(390, 1000),
          events: events,
        );
        container.read(routerProvider).go(Routes.eventLocation(id));
        await tester.pumpAndSettle();
      }

      const warning = 'This also deletes a report you wrote.';

      testWidgets('delete, This and following warns', (tester) async {
        final (events, id) = await weekly();
        await openOccurrence(tester, events, id);

        await tester.tap(find.byTooltip('Delete event'));
        await tester.pumpAndSettle();
        expect(find.text(warning), findsNothing);
        await tester.tap(find.text('This and following events'));
        await tester.pumpAndSettle();

        expect(find.text(warning), findsOneWidget);
      });

      testWidgets('a new repeat warns', (tester) async {
        final (events, id) = await weekly();
        await openOccurrence(tester, events, id);

        await tester.tap(find.byTooltip('Edit event'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Every 2 weeks'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.text(warning), findsOneWidget);
      });

      testWidgets('a new title does not warn', (tester) async {
        final (events, id) = await weekly();
        await openOccurrence(tester, events, id);

        await tester.tap(find.byTooltip('Edit event'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('This and following events'));
        await tester.pumpAndSettle();

        expect(find.text(warning), findsNothing);
      });
    });
  });
}

/// [day] as the app writes it: with its year when it isn't this year's.
String _day(DateTime day) =>
    dayLabel(lookupAppLocalizations(const Locale('en')), day, today());

DateTime addDaysTo(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);
