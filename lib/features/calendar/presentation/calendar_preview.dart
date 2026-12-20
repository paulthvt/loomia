import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/people_ahead.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/calendar/presentation/calendar_controller.dart';
import 'package:loomia/features/calendar/presentation/calendar_page.dart';
import 'package:loomia/features/calendar/presentation/event_page.dart';
import 'package:loomia/features/calendar/presentation/report_view.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_page.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// The Calendar and an event, for `flutter widget-preview start`, on a fixed
/// day so the goldens never follow the clock: the Figma's October 2026,
/// today the 7th, the 8th selected. Mobile shows the timeline with an
/// afternoon gap holding now (15:30) and people due today. Nothing in the
/// app imports this file.
@Preview(group: 'Calendar', name: 'Mobile — light', size: Size(390, 844))
Widget calendarMobileLight() => _app(AppTheme.light, _calendar());

@Preview(group: 'Calendar', name: 'Mobile — dark', size: Size(390, 844))
Widget calendarMobileDark() => _app(AppTheme.dark, _calendar());

@Preview(group: 'Calendar', name: 'Desktop — light', size: Size(1440, 900))
Widget calendarDesktopLight() => _app(AppTheme.light, _calendar(desktop: true));

@Preview(group: 'Calendar', name: 'Month folded — light', size: Size(390, 844))
Widget calendarMonthFoldedLight() =>
    _app(AppTheme.light, _calendar(folded: true));

/// A large system font (#561): the numbers shrink in their circles, the
/// folded week keeps its 48 dp row.
@Preview(
  group: 'Calendar',
  name: 'Month folded, 1.3× text — light',
  size: Size(390, 844),
)
Widget calendarMonthFoldedLargeTextLight() => _app(
  AppTheme.light,
  Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: _calendar(folded: true),
    ),
  ),
);

@Preview(group: 'Calendar', name: '3 days — light', size: Size(390, 844))
Widget calendarThreeDaysLight() =>
    _app(AppTheme.light, _calendar(mode: CalendarMode.threeDays));

@Preview(group: 'Calendar', name: 'Week — light', size: Size(390, 844))
Widget calendarWeekLight() =>
    _app(AppTheme.light, _calendar(mode: CalendarMode.week));

/// A large system font (#562): the title scales down instead of "…", the
/// one-line headings and the narrow columns' cards hold.
@Preview(
  group: 'Calendar',
  name: 'Week, 1.3× text — light',
  size: Size(390, 844),
)
Widget calendarWeekLargeTextLight() => _app(
  AppTheme.light,
  Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: _calendar(mode: CalendarMode.week),
    ),
  ),
);

@Preview(group: 'Calendar', name: 'Week desktop — light', size: Size(1440, 900))
Widget calendarWeekDesktopLight() =>
    _app(AppTheme.light, _calendar(mode: CalendarMode.week, desktop: true));

@Preview(group: 'Calendar', name: 'Event — light', size: Size(390, 844))
Widget eventMobileLight() => _app(
  AppTheme.light,
  Scaffold(
    body: EventView(
      event: _events[1],
      people: eventPeople(_events[1], _people),
      now: DateTime(2026, 10, 7, 9),
      onAddPeople: () {},
      onRemove: (_) {},
      onGoing: (_) {},
      onFollowedUp: (_) {},
      onOpenPerson: (_) {},
      onMarkDone: () {},
      onEdit: () {},
      onDelete: () {},
      onOpenPlace: (_) {},
      onJoin: (_) {},
      steps: _workshopSteps,
      onTick: (_, _) {},
    ),
  ),
);

@Preview(group: 'Calendar', name: 'Event — dark', size: Size(390, 844))
Widget eventMobileDark() => _app(
  AppTheme.dark,
  Scaffold(
    body: EventView(
      event: _events[1],
      people: eventPeople(_events[1], _people),
      now: DateTime(2026, 10, 7, 9),
      onAddPeople: () {},
      onRemove: (_) {},
      onGoing: (_) {},
      onFollowedUp: (_) {},
      onOpenPerson: (_) {},
      onMarkDone: () {},
      onEdit: () {},
      onDelete: () {},
      onOpenPlace: (_) {},
      onJoin: (_) {},
      steps: _workshopSteps,
      onTick: (_, _) {},
    ),
  ),
);

@Preview(group: 'Calendar', name: 'Event done — light', size: Size(390, 844))
Widget eventDoneMobileLight() => _app(
  AppTheme.light,
  Scaffold(
    body: EventView(
      event: _done,
      people: eventPeople(_done, _people),
      now: DateTime(2026, 10, 9, 9),
      onAddPeople: () {},
      onRemove: (_) {},
      onGoing: (_) {},
      onFollowedUp: (_) {},
      onOpenPerson: (_) {},
      onMarkDone: () {},
      onEdit: () {},
      onDelete: () {},
      onOpenPlace: (_) {},
      onJoin: (_) {},
      steps: _workshopSteps,
      onTick: (_, _) {},
    ),
  ),
);

/// A mentoring call (#483): prep notes, the previous report, the report
/// partly written.
@Preview(group: 'Calendar', name: 'Event report — light', size: Size(390, 1740))
Widget eventReportMobileLight() => ProviderScope(
  child: _app(
    AppTheme.light,
    Scaffold(
      body: EventView(
        event: _call,
        people: eventPeople(_call, _people),
        now: DateTime(2026, 10, 22, 18, 10),
        onAddPeople: () {},
        onRemove: (_) {},
        onGoing: (_) {},
        onFollowedUp: (_) {},
        onOpenPerson: (_) {},
        onMarkDone: () {},
        onEdit: () {},
        onDelete: () {},
        onOpenPlace: (_) {},
        onJoin: (_) {},
        steps: const [],
        onTick: (_, _) {},
        report: _call.report!,
        previousReport: _previousCall,
        followUps: _callFollowUps,
        sent: _callSent,
        onAddFollowUp: () {},
        onRemoveSent: (_) {},
      ),
    ),
  ),
);

/// The previous call's report, as its sheet shows it: the empty section
/// left out.
@Preview(group: 'Calendar', name: 'Report — light', size: Size(390, 844))
Widget reportViewLight() => _app(
  AppTheme.light,
  Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ReportView(
          report: _previousCall.report!,
          day: _previousCall.day,
          followUps: _callFollowUps,
          sent: _callSent,
          onOpenEvent: () {},
        ),
      ),
    ),
  ),
);

/// Agreed on the call (#574): one to do, one done.
final _callFollowUps = [
  Task(
    id: 'f1',
    title: 'Send her the workshop guide',
    note: null,
    dueOn: DateTime(2026, 10, 23),
    doneOn: null,
    createdAt: DateTime(2026, 10, 22, 18, 30),
    eventId: 'm2',
  ),
  Task(
    id: 'f2',
    title: 'Call the supplier about her kit',
    note: null,
    dueOn: DateTime(2026, 10, 22),
    doneOn: DateTime(2026, 10, 22),
    createdAt: DateTime(2026, 10, 22, 18, 20),
    eventId: 'm2',
  ),
];

/// Sent to Claire, connected and getting tasks (#574).
final _callSent = [
  SentFollowUp(
    id: 's1',
    eventId: 'm2',
    title: 'Pick her kit',
    dueOn: DateTime(2026, 10, 26),
    name: 'Claire',
    sentAt: DateTime(2026, 10, 22, 18, 40),
  ),
];

final _call = CalendarEvent(
  id: 'm2',
  title: 'Mentoring Claire',
  startsAt: DateTime(2026, 10, 22, 18),
  endsAt: DateTime(2026, 10, 22, 18, 45),
  link: 'https://meet.google.com/abc-defg-hij',
  notes:
      'Getting started: which kit?\nTraining, any questions?\nGoals '
      'this month',
  attendees: const [Attendee(personId: 'p1')],
  eventWorkflowId: 'mentorat',
  color: TagColor.sky,
  report: const [
    (
      label: 'Topics covered',
      text: 'Her starter kit, this week\'s training, her November goals.',
    ),
    (label: 'Actions done, in progress and planned', text: 'Kit chosen.'),
    (label: 'Issues encountered', text: ''),
    (label: 'Other', text: ''),
  ],
);

final _previousCall = CalendarEvent(
  id: 'm1',
  title: 'Mentoring Claire',
  startsAt: DateTime(2026, 10, 8, 18),
  attendees: const [Attendee(personId: 'p1', came: true)],
  eventWorkflowId: 'mentorat',
  color: TagColor.sky,
  doneAt: DateTime(2026, 10, 8, 19),
  report: const [
    (
      label: 'Topics covered',
      text: 'Getting started, her first orders, the December workshop.',
    ),
    (
      label: 'Actions done, in progress and planned',
      text: 'First order placed. Training module 1 started.',
    ),
    (label: 'Issues encountered', text: 'Short on time in the evenings.'),
    (label: 'Other', text: ''),
  ],
);

/// A task's page (#390): timed, its bell on, repeating, with a note.
@Preview(group: 'Calendar', name: 'Task — light', size: Size(390, 844))
Widget taskMobileLight() => _app(
  AppTheme.light,
  Scaffold(
    body: TaskView(
      task: Task(
        id: 't5',
        title: 'Call the supplier',
        note: 'Ask about the 10 ml bottles',
        dueOn: DateTime(2026, 10, 22),
        doneOn: null,
        createdAt: DateTime(2026, 10, 5),
        dueTime: (hour: 14, minute: 0),
        repeat: (
          every: 1,
          unit: RepeatUnit.week,
          from: DateTime(2026, 10, 22),
          until: null,
          scheduledOn: DateTime(2026, 10, 22),
        ),
      ),
      now: DateTime(2026, 10, 20, 9),
      busy: false,
      onTick: () {},
      onEdit: () {},
      onDelete: () {},
      onPostpone: (_) {},
    ),
  ),
);

@Preview(group: 'Calendar', name: 'Task — dark', size: Size(390, 844))
Widget taskMobileDark() => _app(
  AppTheme.dark,
  Scaffold(
    body: TaskView(
      task: Task(
        id: 't5',
        title: 'Call the supplier',
        note: 'Ask about the 10 ml bottles',
        dueOn: DateTime(2026, 10, 22),
        doneOn: null,
        createdAt: DateTime(2026, 10, 5),
        dueTime: (hour: 14, minute: 0),
        repeat: (
          every: 1,
          unit: RepeatUnit.week,
          from: DateTime(2026, 10, 22),
          until: null,
          scheduledOn: DateTime(2026, 10, 22),
        ),
      ),
      now: DateTime(2026, 10, 20, 9),
      busy: false,
      onTick: () {},
      onEdit: () {},
      onDelete: () {},
      onPostpone: (_) {},
    ),
  ),
);

final _done = CalendarEvent(
  id: _events[1].id,
  title: _events[1].title,
  startsAt: _events[1].startsAt,
  endsAt: _events[1].endsAt,
  place: _events[1].place,
  link: _events[1].link,
  notes: _events[1].notes,
  attendees: [
    const Attendee(personId: 'p1', came: true), // Claire
    const Attendee(personId: 'p2', came: false), // Amélie
    const Attendee(personId: 'p3', came: true), // Sarah
    const Attendee(personId: 'p4', came: true), // Marie
    const Attendee(personId: 'p5', came: true), // Bruno
  ],
  doneAt: DateTime(2026, 10, 9, 9),
  stepsDone: {..._events[1].stepsDone, 'thank': DateTime(2026, 10, 9)},
);

final _today = DateTime(2026, 10, 7);
final _selected = DateTime(2026, 10, 8);
final _ninth = DateTime(2026, 10, 9);

/// Five people as in the Figma: sorted by name. Marie's birthday is the
/// 8th (#670), so every layout shows a date.
final _people = [
  Person(
    id: 'p2',
    name: 'Amélie Rousseau',
    stage: Stage.prospect,
    stageSince: DateTime(2026, 9),
  ),
  Person(
    id: 'p5',
    name: 'Bruno Keller',
    stage: Stage.team,
    stageSince: DateTime(2026, 9),
  ),
  Person(
    id: 'p1',
    name: 'Claire Moreau',
    stage: Stage.prospect,
    stageSince: DateTime(2026, 9),
  ),
  Person(
    id: 'p4',
    name: 'Marie Dupont',
    stage: Stage.customer,
    stageSince: DateTime(2026, 9),
    dates: const [
      PersonDate(
        id: 'd1',
        kind: DateKind.birthday,
        month: 10,
        day: 8,
        year: 1985,
        remindAhead: 3,
        updatedAt: '',
      ),
    ],
  ),
  Person(
    id: 'p3',
    name: 'Sarah Lemaire',
    stage: Stage.prospect,
    stageSince: DateTime(2026, 9),
  ),
];

/// As in the Figma: a done event on the 3rd, two on the 8th, one on the
/// 14th, two on the 21st, one on the 27th.
final _events = [
  CalendarEvent(
    id: 'e0',
    title: 'Workshop',
    startsAt: DateTime(2026, 10, 3, 10),
  ),
  CalendarEvent(
    id: 'e1',
    title: 'Essential oils for sleep',
    startsAt: DateTime(2026, 10, 8, 19),
    endsAt: DateTime(2026, 10, 8, 21),
    place: 'Studio Lumière, 4 rue Mercière, Lyon',
    link: 'https://meet.google.com/abc-defg-hij',
    notes: 'Bring the diffuser and ten sample vials. Doors open at 18:45.',
    // As in Figma "Event — invited / going": two going, three invited.
    attendees: [
      const Attendee(personId: 'p1'), // Claire
      Attendee(
        personId: 'p2', // Amélie
        going: false,
        invitedOn: DateTime(2026, 10, 6),
        followUpOn: DateTime(2026, 10, 9),
      ),
      Attendee(
        personId: 'p3', // Sarah
        going: false,
        invitedOn: DateTime(2026, 10, 1),
        followedUpOn: DateTime(2026, 10, 5),
        followUpOn: DateTime(2026, 10, 8),
      ),
      const Attendee(personId: 'p4'), // Marie
      Attendee(
        personId: 'p5', // Bruno
        going: false,
        invitedOn: DateTime(2026, 10, 1),
        followUpOn: DateTime(2026, 10, 4),
      ),
    ],
    eventWorkflowId: 'workshop',
    color: TagColor.violet,
    stepsDone: {'remind': DateTime(2026, 10, 7)},
  ),
  CalendarEvent(
    id: 'e2',
    title: 'New member training',
    startsAt: DateTime(2026, 10, 8, 14),
    endsAt: DateTime(2026, 10, 8, 15),
    link: 'https://meet.google.com/abc-defg-hij',
    attendees: [
      const Attendee(personId: 'p1', came: false),
      const Attendee(personId: 'p3', came: false),
      const Attendee(personId: 'p5', came: false),
    ],
  ),
  CalendarEvent(
    id: 'e3',
    title: 'Product evening',
    startsAt: DateTime(2026, 10, 14, 19, 30),
  ),
  CalendarEvent(
    id: 'e4',
    title: 'Workshop',
    startsAt: DateTime(2026, 10, 21, 10),
  ),
  CalendarEvent(
    id: 'e5',
    title: 'Training',
    startsAt: DateTime(2026, 10, 21, 18),
  ),
  CalendarEvent(
    id: 'e6',
    title: 'Workshop',
    startsAt: DateTime(2026, 10, 27, 19),
  ),
];

/// None on the 8th, so its timeline (free time, now, people due) shows
/// within 844: an open (repeating, #376), a done one and one at 14:00
/// (#377) on the 9th; one alone on the 10th (a hollow dot); one on the
/// 21st, after its two events' dots.
final _tasks = [
  Task(
    id: 't1',
    title: 'Order flyers',
    note: 'For the workshop',
    dueOn: _ninth,
    doneOn: null,
    createdAt: DateTime(2026, 10, 1),
    repeat: (
      every: 1,
      unit: RepeatUnit.month,
      from: _ninth,
      until: null,
      scheduledOn: _ninth,
    ),
  ),
  Task(
    id: 't2',
    title: 'Print the price list',
    note: null,
    dueOn: _ninth,
    doneOn: _today,
    createdAt: DateTime(2026, 10, 2),
  ),
  Task(
    id: 't3',
    title: 'Restock samples',
    note: null,
    dueOn: DateTime(2026, 10, 10),
    doneOn: null,
    createdAt: DateTime(2026, 10, 3),
  ),
  Task(
    id: 't4',
    title: 'Call the venue',
    note: null,
    dueOn: DateTime(2026, 10, 21),
    doneOn: null,
    createdAt: DateTime(2026, 10, 4),
  ),
  // A time (#377): its chip in the lists, its block on the desktop week.
  Task(
    id: 't5',
    title: 'Call the supplier',
    note: 'Ask about the 10 ml bottles',
    dueOn: _ninth,
    doneOn: null,
    createdAt: DateTime(2026, 10, 5),
    dueTime: (hour: 14, minute: 0),
  ),
];

/// People due (#378): with Sarah's follow-up, five on the 8th (Léa twice),
/// Amélie's follow-up on the 9th, two on the 15th.
final _dueAbout = [
  _remind('d1', 'Camille Roux', [('Call back about the diffuser', _selected)]),
  _remind('d2', 'Hugo Martin', [('Follow up about the workshop', _selected)]),
  _remind('d3', 'Léa Fontaine', [
    ('Book the unboxing call', _selected),
    ('Send the samples', _selected),
  ]),
  _remind('d4', 'Nina Garnier', [('Send a first message', _selected)]),
  _remind('d5', 'Julie Martin', [
    ('Ask how the oils went', DateTime(2026, 10, 15)),
  ]),
  _remind('d6', 'Paul Girard', [
    ('Send the catalogue', DateTime(2026, 10, 15)),
  ]),
];

/// The people of [_dueAbout], each with their tasks about them.
final _due = [for (final (person, _) in _dueAbout) person];
final _dueTasks = [for (final (_, tasks) in _dueAbout) ...tasks];

(Person, List<Task>) _remind(
  String id,
  String name,
  List<(String, DateTime)> tasks,
) => (
  Person(
    id: id,
    name: name,
    stage: Stage.prospect,
    stageSince: DateTime(2026, 9),
  ),
  [
    for (final (index, (title, on)) in tasks.indexed)
      Task(
        id: '$id-$index',
        title: title,
        note: null,
        dueOn: on,
        doneOn: null,
        createdAt: DateTime(2026, 10, 1, index),
        personId: id,
      ),
  ],
);

final _workshopSteps = [
  const EventWorkflowStep(
    id: 'remind',
    label: "Remind everyone it's tomorrow",
    days: -1,
  ),
  const EventWorkflowStep(
    id: 'thank',
    label: 'Send a thank-you and the notes',
    days: 1,
  ),
];

Widget _calendar({
  bool desktop = false,
  CalendarMode mode = CalendarMode.month,
  bool folded = false,
}) => CalendarView(
  events: AsyncData(_events),
  tasks: _tasks,
  people: PeopleAhead(
    people: [..._people, ..._due],
    workflows: const [],
    events: _events,
    tasks: _dueTasks,
    today: _today,
  ),
  selection: (
    mode: mode,
    month: DateTime(2026, 10),
    day: _selected,
    from: _selected,
  ),
  today: _today,
  // Month mode (mobile): Oct 8 15:30, in the afternoon gap between events,
  // so "N people to follow up" shows. 3 days/week: Oct 7 15:30, visible in
  // the hour grid. Desktop week: Oct 7 11:15.
  now: mode == CalendarMode.month
      ? DateTime(2026, 10, 8, 15, 30)
      : (desktop
            ? DateTime(2026, 10, 7, 11, 15)
            : DateTime(2026, 10, 7, 15, 30)),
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
  // The month folded to the selected week (#561).
  folded: folded,
  onFold: folded ? (_) {} : null,
);

Widget _app(ThemeData theme, Widget home) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    // The preview is its own app: without the delegates, any component that
    // reads AppLocalizations throws here.
    localizationsDelegates: localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: home,
  );
}
