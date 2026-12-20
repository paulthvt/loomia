import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/business_model/business_model.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/goals/domain/month_plan.dart';
import 'package:loomia/features/goals/presentation/goals_controller.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/notifications/presentation/nudge_card.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/team/domain/check_in.dart';
import 'package:loomia/features/today/domain/due.dart';
import 'package:loomia/features/today/domain/today_events.dart';
import 'package:loomia/features/today/presentation/today_page.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/features/workflows/domain/workflow.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Today in both modes and both layouts, for `flutter widget-preview start`,
/// on a fixed morning so the goldens never follow the clock. Eleven people
/// are due: among them a birthday (#670), an LRP renewal (#317), an unboxing call to plan
/// (#315), a workshop follow-up (#314) and a finished Samples asking what's
/// next (#316). A phone shows five rows and the rest behind "more", a
/// desktop six.
/// Nothing in the app imports this file.
@Preview(group: 'Today', name: 'Mobile — light', size: Size(390, 844))
Widget todayMobileLight() => _app(
  AppTheme.light,
  _book,
  tasks: _tasks,
  goals: _goals,
  done: 2,
  checkIns: _catchUp,
);

@Preview(group: 'Today', name: 'Mobile — dark', size: Size(390, 844))
Widget todayMobileDark() =>
    _app(AppTheme.dark, _book, tasks: _tasks, goals: _goals, done: 2);

@Preview(group: 'Today', name: 'Desktop — light', size: Size(1440, 900))
Widget todayDesktopLight() => _app(
  AppTheme.light,
  _book,
  tasks: _tasks,
  goals: _goals,
  done: 2,
  checkIns: _catchUp,
);

@Preview(group: 'Today', name: 'Desktop — dark', size: Size(1440, 900))
Widget todayDesktopDark() =>
    _app(AppTheme.dark, _book, tasks: _tasks, goals: _goals, done: 2);

@Preview(group: 'Today', name: 'Empty — light', size: Size(390, 844))
Widget todayEmptyLight() => _app(AppTheme.light, const [], done: 0);

/// Everything on the list ticked: the hero stays, full (#292), and Catch
/// up is open (#342).
@Preview(group: 'Today', name: 'All done — light', size: Size(390, 844))
Widget todayAllDoneMobileLight() =>
    _app(AppTheme.light, const [], goals: _goals, done: 3, checkIns: _catchUp);

@Preview(group: 'Today', name: 'All done — dark', size: Size(390, 844))
Widget todayAllDoneMobileDark() =>
    _app(AppTheme.dark, const [], goals: _goals, done: 3, checkIns: _catchUp);

/// Everything ticked on desktop: the band carries the moment and Catch up
/// leads the main column (#518).
@Preview(
  group: 'Today',
  name: 'All done desktop — light',
  size: Size(1440, 900),
)
Widget todayAllDoneDesktopLight() =>
    _app(AppTheme.light, const [], goals: _goals, done: 15, checkIns: _catchUp);

@Preview(group: 'Today', name: 'All done desktop — dark', size: Size(1440, 900))
Widget todayAllDoneDesktopDark() =>
    _app(AppTheme.dark, const [], goals: _goals, done: 15, checkIns: _catchUp);

@Preview(group: 'Today', name: 'Events — light', size: Size(390, 844))
Widget todayEventsMobileLight() => _app(
  AppTheme.light,
  [
    _due('Sarah Martin', 2, DateTime(2026, 9, 26)),
    _due('Claire Dubois', 1, DateTime(2026, 9, 28)),
    _due('Julie Bernard', 1, DateTime(2026, 9, 29)),
  ],
  events: _events,
  now: DateTime(2026, 9, 29, 18, 50),
  done: 1,
);

/// Today's one-time offer of the daily summary, below Priority (#270), its
/// time a button (#288).
@Preview(group: 'Today', name: 'Nudge — light', size: Size(390, 844))
Widget todayNudgeMobileLight() => _app(
  AppTheme.light,
  [
    _due('Sarah Martin', 2, DateTime(2026, 9, 26)),
    _due('Claire Dubois', 1, DateTime(2026, 9, 28)),
  ],
  nudge: NudgeCard(
    time: '7:00 PM',
    onPickTime: () {},
    onTurnOn: () {},
    onNotNow: () {},
  ),
  done: 1,
);

/// Catch up folded under a short Priority list, as a phone shows it
/// (#342, Figma frame 1).
@Preview(group: 'Today', name: 'Catch up — light', size: Size(390, 844))
Widget todayCatchUpMobileLight() => _app(
  AppTheme.light,
  [
    _due('Sarah Martin', 2, DateTime(2026, 9, 26)),
    _due('Claire Dubois', 1, DateTime(2026, 9, 28)),
  ],
  done: 1,
  checkIns: _catchUp,
);

final _now = DateTime(2026, 9, 29, 9);

/// September planned and not closed: on the 29th, the line reads "150 PV to
/// go · 1 day left" and the close-and-plan card shows, as in the Figma.
final GoalsMonth _goals = (
  month: DateTime(2026, 9),
  plan: _september,
  progress: const Progress(
    ownVolume: 2650,
    prospects: 5,
    customers: 4,
    teamMembers: 1,
    loyalty: 2,
  ),
  forecast: 1,
  plans: [_september],
);

final _september = MonthPlan(
  month: DateTime(2026, 9),
  ownVolumeTarget: 2800,
  prospectsTarget: 8,
);

final _samples = Workflow(
  id: 'samples',
  stage: Stage.prospect,
  name: 'Samples',
  isDefault: true,
  steps: const [
    WorkflowStep(
      id: 's1',
      position: 1,
      label: 'Send a first message',
      days: 0,
      messageTemplateId: 'first',
    ),
    WorkflowStep(id: 's2', position: 2, label: 'Send the samples', days: 1),
    WorkflowStep(
      id: 's3',
      position: 3,
      label: 'Ask how they liked them',
      days: 4,
    ),
  ],
);

/// Steps above point at these (#628): their cards offer Message.
const _templates = [
  MessageTemplate(id: 'first', name: 'First contact', body: 'Hi'),
  MessageTemplate(id: 'unboxing', name: 'Unboxing call', body: 'Hi'),
];

Person _sample(String name, {Stage stage = Stage.prospect}) => Person(
  id: name,
  name: name,
  stage: stage,
  stageSince: DateTime.utc(2026, 9),
);

Due _due(String name, int step, DateTime due) => DueStep(
  _sample(name),
  OnStep(
    workflow: _samples,
    step: _samples.steps[step - 1],
    index: step,
    total: _samples.steps.length,
    due: due,
  ),
);

Due _reminder(String name, String text, DateTime due, {Repeat? repeat}) =>
    DueTask(
      _sample(name),
      Task(
        id: 'r-$name',
        title: text,
        note: null,
        dueOn: due,
        doneOn: null,
        createdAt: DateTime.utc(2026, 9),
        repeat: repeat == null
            ? null
            : (
                every: repeat.every,
                unit: repeat.unit,
                from: repeat.from,
                until: repeat.until,
                scheduledOn: due,
              ),
        personId: name,
      ),
    );

/// Invited to a workshop on Thursday, not going yet, due a follow-up [due].
Due _followUp(String name, DateTime due) => DueFollowUp(
  _sample(name),
  CalendarEvent(
    id: 'workshop',
    title: 'Huiles et sommeil',
    startsAt: DateTime(2026, 10, 1, 19),
  ),
  Attendee(
    personId: name,
    going: false,
    invitedOn: DateTime(2026, 9, 25),
    followUpOn: due,
  ),
);

final _newCustomer = Workflow(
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
      messageTemplateId: 'unboxing',
    ),
    WorkflowStep(id: 'access', position: 2, label: 'Give VIP access', days: 0),
    WorkflowStep(
      id: 'consult',
      position: 3,
      label: 'Propose a consultation',
      days: 15,
    ),
  ],
);

/// An event step to plan (#315): Plan and Later instead of the ring.
Due _toPlan(String name, DateTime due) => DueStep(
  _sample(name, stage: Stage.customer),
  OnStep(
    workflow: _newCustomer,
    step: _newCustomer.steps.first,
    index: 1,
    total: _newCustomer.steps.length,
    due: due,
  ),
);

/// Done with Samples, asked what comes next (#316).
Due _whatsNext(String name) => DueNext(
  Person(
    id: name,
    name: name,
    stage: Stage.prospect,
    stageSince: DateTime.utc(2026, 9),
    place: (
      workflowId: 'samples',
      atPosition: 1e9,
      lastTick: DateTime(2026, 9, 28),
    ),
    needsNext: true,
  ),
  _samples,
);

/// An LRP renewing on October 1st, asked from September 28th (#317).
Due _renewal(String name) => DueLoyalty(
  Person(
    id: name,
    name: name,
    stage: Stage.customer,
    stageSince: DateTime.utc(2026, 3),
    loyaltySince: DateTime(2026, 3, 1),
    loyaltyDay: 1,
  ),
  DateTime(2026, 10),
);

/// A birthday on October 1st, turning 41, asked a week ahead (#670).
Due _birthday(String name) => DueDate(
  _sample(name, stage: Stage.customer),
  const PersonDate(
    id: 'birthday',
    kind: DateKind.birthday,
    month: 10,
    day: 1,
    year: 1985,
    remindAhead: 7,
    updatedAt: '',
  ),
  DateTime(2026, 10),
);

/// Oldest first, then by name, as `dueToday` sorts.
final _book = [
  _birthday('Marie Dupont'),
  _due('Sarah Martin', 2, DateTime(2026, 9, 26)),
  _renewal('Anna Lopez'),
  _due('Claire Dubois', 1, DateTime(2026, 9, 28)),
  _toPlan('Julie Martin', DateTime(2026, 9, 28)),
  _followUp('Marc Petit', DateTime(2026, 9, 28)),
  _whatsNext('Sophie Bernard'),
  _reminder(
    'Julie Bernard',
    'Call back about the diffuser',
    DateTime(2026, 9, 29),
    // Repeating (#486): its line says how.
    repeat: (
      every: 1,
      unit: RepeatUnit.month,
      from: DateTime(2026, 8, 29),
      until: null,
      scheduledOn: DateTime(2026, 9, 29),
    ),
  ),
  _due('Julie Bernard', 1, DateTime(2026, 9, 29)),
  _due('Léa Petit', 2, DateTime(2026, 9, 29)),
  _due('Marie Lefèvre', 3, DateTime(2026, 9, 29)),
  _due('Nadia Roux', 1, DateTime(2026, 9, 29)),
];

CheckIn _catchUpRow(
  String name,
  CheckInReason reason,
  DateTime since, {
  DateTime? joined,
  bool talked = false,
}) => (
  person: Person(
    id: name,
    name: name,
    stage: Stage.team,
    stageSince: joined ?? since,
    lastContactOn: talked ? since : null,
  ),
  reason: reason,
  since: since,
  days: daysBetween(since, DateTime(2026, 9, 29)),
);

/// As in the Figma (#342): oldest first, one of each reason. Folded on a
/// phone with Priority rows, open when all is done, in the side column on
/// desktop.
final _catchUp = [
  _catchUpRow(
    'Léa Moreau',
    CheckInReason.quiet,
    DateTime(2026, 7, 12),
    joined: DateTime(2025, 2),
    talked: true,
  ),
  _catchUpRow(
    'Camille Roux',
    CheckInReason.quiet,
    DateTime(2026, 8, 20),
    joined: DateTime(2023, 5, 4),
  ),
  _catchUpRow(
    'Hugo Lambert',
    CheckInReason.quiet,
    DateTime(2026, 8, 28),
    joined: DateTime(2025, 6),
    talked: true,
  ),
  _catchUpRow('Bruno Garcia', CheckInReason.isNew, DateTime(2026, 9, 24)),
];

final _eventWorkflow = EventWorkflow(
  id: 'product-evening',
  name: 'Product evening',
  steps: [
    const EventWorkflowStep(
      id: 'remind',
      label: 'Remind everyone it\'s tomorrow',
      days: -1,
    ),
  ],
);

final _events = (
  today: [
    // Over by 18:50: stepped back (#451).
    CalendarEvent(
      id: 'coffee',
      title: 'Coffee with Emma',
      startsAt: DateTime(2026, 9, 29, 9, 0),
      endsAt: DateTime(2026, 9, 29, 10, 0),
      place: 'Café du Port',
    ),
    CalendarEvent(
      id: 'oils',
      title: 'Essential oils for sleep',
      startsAt: DateTime(2026, 9, 29, 19, 0),
      endsAt: DateTime(2026, 9, 29, 20, 30),
      link: 'https://meet.example.com/oils',
      attendees: List.generate(
        6,
        (i) => Attendee(personId: 'person$i', came: false),
      ),
    ),
  ],
  toMark: [
    CalendarEvent(
      id: 'training',
      title: 'New member training',
      startsAt: DateTime(2026, 9, 22, 14, 0),
      endsAt: DateTime(2026, 9, 22, 16, 0),
      attendees: List.generate(
        3,
        (i) => Attendee(personId: 'person${i + 10}', came: false),
      ),
    ),
  ],
  steps: [
    (
      event: CalendarEvent(
        id: 'product',
        title: 'Product evening',
        startsAt: DateTime(2026, 9, 30, 19, 0),
        eventWorkflowId: 'product-evening',
        color: TagColor.teal,
      ),
      step: _eventWorkflow.steps[0],
      due: DateTime(2026, 9, 29),
    ),
  ],
);

final _tasks = [
  Task(
    id: 't1',
    title: 'Order new samples',
    note: 'Essential oils collection',
    dueOn: DateTime(2026, 9, 29),
    doneOn: null,
    createdAt: DateTime.utc(2026, 9, 20),
    // Comes back every month (#376): the repeat icon after the title.
    repeat: (
      every: 1,
      unit: RepeatUnit.month,
      from: DateTime(2026, 8, 29),
      until: null,
      scheduledOn: DateTime(2026, 9, 29),
    ),
  ),
  Task(
    id: 't2',
    title: 'Call supplier',
    note: null,
    dueOn: DateTime(2026, 9, 27),
    doneOn: null,
    createdAt: DateTime.utc(2026, 9, 18),
  ),
];

Widget _app(
  ThemeData theme,
  List<Due> due, {
  List<Task> tasks = const [],
  GoalsMonth? goals,
  TodayEvents events = noTodayEvents,
  DateTime? now,
  Widget? nudge,
  int? done,
  List<CheckIn> checkIns = const [],
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    // The preview is its own app: without the delegates, any component that
    // reads AppLocalizations throws here.
    localizationsDelegates: localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: TodayView(
      due: AsyncData(due),
      tasks: AsyncData(tasks),
      done: done,
      now: now ?? _now,
      firstName: 'Pauline',
      onTick: (_) {},
      onTickTask: (_) {},
      onGoing: (_) {},
      onFollowedUp: (_) {},
      onRemoveInvite: (_) {},
      onPlan: (_) {},
      onLater: (_) {},
      templates: _templates,
      onMessage: (_) {},
      onMessageDate: (_) {},
      onNext: (_) {},
      onOpen: (_) {},
      onOpenTask: (_) {},
      onRetry: () {},
      onRefresh: () async {},
      goals: goals,
      model: BusinessModel.doterra,
      events: events,
      onOpenEvent: (_) {},
      onMarkDone: (_) {},
      onTickStep: (_) {},
      onJoin: (_) {},
      nudge: nudge,
      checkIns: checkIns,
    ),
  );
}
