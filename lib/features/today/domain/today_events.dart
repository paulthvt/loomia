import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';

/// How far back Today looks for events to mark and steps left undone. Older
/// ones stay on the event's screen.
const int todayEventsDays = 14;

/// Join opens this long before the start.
const Duration joinEarly = Duration(minutes: 15);

/// Without an end time, Join stays this long after the start.
const Duration joinWithoutEnd = Duration(hours: 2);

typedef DueEventStep = ({
  CalendarEvent event,
  EventWorkflowStep step,
  DateTime due,
});

typedef TodayEvents = ({
  List<CalendarEvent> today,
  List<CalendarEvent> toMark,
  List<DueEventStep> steps,
});

const TodayEvents noTodayEvents = (today: [], toMark: [], steps: []);

extension TodayEventsEmpty on TodayEvents {
  bool get isEmpty => today.isEmpty && toMark.isEmpty && steps.isEmpty;
}

/// What Today's Events section shows at [now]: today's events not yet to
/// mark; events started within [todayEventsDays] days that can be marked
/// done and start a workflow for someone (#300: marking a plain event is
/// left to its page); and checklist steps due from [todayEventsDays] days
/// ago through today, not ticked. A step set before the event is
/// preparation: from the event's day it is no longer worth doing, and only
/// the event's screen lists it. Each list earliest first.
TodayEvents todayEvents(
  List<CalendarEvent> events,
  List<EventWorkflow> workflows,
  DateTime now,
) {
  final day = DateTime(now.year, now.month, now.day);
  final from = DateTime(day.year, day.month, day.day - todayEventsDays);
  final markable = byStart(
    events.where(
      (event) =>
          event.canMarkDone(now) &&
          event.eventWorkflowId != null &&
          !canJoin(event, now) &&
          !event.day.isBefore(from),
    ),
  );
  // A series asks once, about its latest (#298): not one row per week.
  final latest = {
    for (final event in markable)
      if (event.series case final series?) series.id: event,
  };
  final toMark = [
    for (final event in markable)
      if (event.series == null || latest[event.series!.id] == event) event,
  ];
  final today = [
    for (final event in eventsOn(events, day))
      if (!toMark.contains(event)) event,
  ];
  final steps =
      <DueEventStep>[
        for (final event in byStart(events))
          if (findEventWorkflow(workflows, event.eventWorkflowId)
              case final workflow?)
            for (final step in workflow.steps)
              if (!event.stepsDone.containsKey(step.id) &&
                  !stepSkipped(event, step) &&
                  (step.days >= 0 || day.isBefore(event.day)))
                if (stepDue(event, step) case final due
                    when !due.isAfter(day) && !due.isBefore(from))
                  (event: event, step: step, due: due),
      ]..sort((a, b) {
        final byDue = a.due.compareTo(b.due);
        return byDue != 0
            ? byDue
            : a.event.startsAt.compareTo(b.event.startsAt);
      });
  return (today: today, toMark: toMark, steps: steps);
}

bool canJoin(CalendarEvent event, DateTime now) {
  if (event.link == null) return false;
  final opens = event.startsAt.subtract(joinEarly);
  final closes = event.endsAt ?? event.startsAt.add(joinWithoutEnd);
  return !now.isBefore(opens) && now.isBefore(closes);
}
