import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/workflows/domain/event_workflow.dart';

/// Someone invited to an event: going or not yet (#314), and whether they
/// were there once it is marked done. Days are local midnights.
class Attendee {
  const Attendee({
    required this.personId,
    this.came = false,
    this.going = true,
    this.invitedOn,
    this.followedUpOn,
    this.followUpLater,
    this.followUpOn,
  });

  final String personId;
  final bool came;

  /// They said yes. On a group event, people start not going: invited.
  final bool going;
  final DateTime? invitedOn;
  final DateTime? followedUpOn;

  /// Later from Today (#607): not followed up before this day.
  final DateTime? followUpLater;

  /// The server's `follow_up_on`: when to follow up someone not yet going;
  /// null once going or once the event is done.
  final DateTime? followUpOn;

  @override
  bool operator ==(Object other) =>
      other is Attendee &&
      other.personId == personId &&
      other.came == came &&
      other.going == going &&
      other.invitedOn == invitedOn &&
      other.followedUpOn == followedUpOn &&
      other.followUpLater == followUpLater &&
      other.followUpOn == followUpOn;

  @override
  int get hashCode => Object.hash(
    personId,
    came,
    going,
    invitedOn,
    followedUpOn,
    followUpLater,
    followUpOn,
  );

  @override
  String toString() =>
      'Attendee($personId, came: $came, going: $going, invited: $invitedOn, '
      'followed up: $followedUpOn, later: $followUpLater, '
      'follow up: $followUpOn)';
}

/// The series an occurrence was generated from (#298): every [everyWeeks]
/// weeks on [firstOn]'s weekday, until [untilOn] or forever. Days are local
/// midnights.
typedef EventSeries = ({
  String id,
  int everyWeeks,
  DateTime firstOn,
  DateTime? untilOn,
});

/// A checklist step corrected on one event (#607): its own day, its own
/// title, or skipped. Null keeps the step's.
typedef StepOverride = ({DateTime? dueOn, String? label, bool skipped});

/// How a new event repeats; null [untilOn] is forever.
typedef RepeatRule = ({int everyWeeks, DateTime? untilOn});

/// The choices New event offers.
const List<int> repeatWeeks = [1, 2, 4];

/// Something on the calendar: a workshop, a training. [startsAt] and
/// [endsAt] are instants; the calendar reads them in the device's time zone.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.startsAt,
    this.endsAt,
    this.place,
    this.link,
    this.notes,
    this.attendees = const [],
    this.doneAt,
    this.eventWorkflowId,
    this.color,
    this.stepsDone = const {},
    this.stepOverrides = const {},
    this.series,
    this.report,
  });

  final String id;
  final String title;
  final DateTime startsAt;

  /// After [startsAt], the same day (the form has no end date).
  final DateTime? endsAt;

  /// Free text: an address, a café's name.
  final String? place;

  /// An http(s) address, for an online event.
  final String? link;
  final String? notes;

  /// Who is invited, in no order: screens sort them by name.
  final List<Attendee> attendees;

  /// When "Mark who was there" was done. From then on attendance is history.
  final DateTime? doneAt;

  /// The event's workflow: its checklist and what the people there start.
  final String? eventWorkflowId;

  /// Its type's colour (#516), read with the event; null without a type.
  final TagColor? color;

  /// Step id → the day it was ticked.
  final Map<String, DateTime> stepsDone;

  /// Step id → its correction on this event.
  final Map<String, StepOverride> stepOverrides;

  /// The series it is an occurrence of; null for a single event.
  final EventSeries? series;

  /// The report filled after the event, frozen to its type's labels at save.
  final List<ReportEntry>? report;

  bool get done => doneAt != null;

  /// Over by [now] (#451): it has ended, or started when it has no end.
  bool isOver(DateTime now) => (endsAt ?? startsAt).isBefore(now);

  /// How many were there. Meaningful once [done].
  int get cameCount => attendees.where((attendee) => attendee.came).length;

  int get goingCount => attendees.where((attendee) => attendee.going).length;

  /// "Mark who was there" is offered from the start, until it is done, and
  /// only with someone to mark.
  bool canMarkDone(DateTime now) =>
      !done && attendees.isNotEmpty && !startsAt.isAfter(now);

  /// The local calendar day it starts on, as local midnight.
  DateTime get day {
    final local = startsAt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  CalendarEvent withReport(List<ReportEntry>? report) => CalendarEvent(
    id: id,
    title: title,
    startsAt: startsAt,
    endsAt: endsAt,
    place: place,
    link: link,
    notes: notes,
    attendees: attendees,
    doneAt: doneAt,
    eventWorkflowId: eventWorkflowId,
    color: color,
    stepsDone: stepsDone,
    stepOverrides: stepOverrides,
    series: series,
    report: report,
  );
}

/// Someone who was there, as Who was there sends them (#318): a prospect
/// who became a customer, and an order with an [amount] or a [text] (the
/// registration order has one or the other).
typedef There = ({
  String personId,
  bool customer,
  double? amount,
  String? text,
});

/// What the form saves. Text is trimmed and empty text is null by then.
typedef EventDraft = ({
  String title,
  DateTime startsAt,
  DateTime? endsAt,
  String? place,
  String? link,
  String? notes,
  String? eventWorkflowId,
});

/// Earliest first.
List<CalendarEvent> byStart(Iterable<CalendarEvent> events) =>
    [...events]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

/// [events] starting on [day] (local midnight), earliest first.
List<CalendarEvent> eventsOn(List<CalendarEvent> events, DateTime day) =>
    byStart(events.where((event) => event.day == day));

/// How many events start on each local day; days without one are absent.
Map<DateTime, int> eventsPerDay(List<CalendarEvent> events) {
  final counts = <DateTime, int>{};
  for (final event in events) {
    counts.update(event.day, (count) => count + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// [text] as an http(s) link: trimmed, `https://` added when there is no
/// scheme. Null when empty, or when it isn't a web address with a dotted
/// host, which also turns away `javascript:`.
String? normaliseLink(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final link = trimmed.contains('://') ? trimmed : 'https://$trimmed';
  final uri = Uri.tryParse(link);
  if (uri == null ||
      !(uri.isScheme('http') || uri.isScheme('https')) ||
      !uri.host.contains('.')) {
    return null;
  }
  return link;
}

/// [link] as the event screen shows it: without `https://`.
String shownLink(String link) => link.replaceFirst(RegExp('^https?://'), '');

/// Directions to [place] in the maps app: Apple Maps on iOS, Google Maps
/// elsewhere (Android's Maps app opens these links; the web gets the site).
Uri mapsUri(String place, {required bool apple}) => apple
    ? Uri.https('maps.apple.com', '/', {'q': place})
    : Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': place,
      });

/// When [step] is due for [event]: its own day on this event, else the
/// event's local day plus its days.
DateTime stepDue(CalendarEvent event, EventWorkflowStep step) {
  if (event.stepOverrides[step.id]?.dueOn case final due?) return due;
  final day = event.day;
  return DateTime(day.year, day.month, day.day + step.days);
}

/// [step]'s title on [event]: its own, else the step's.
String stepLabel(CalendarEvent event, EventWorkflowStep step) =>
    event.stepOverrides[step.id]?.label ?? step.label;

/// [step] is skipped on [event] only.
bool stepSkipped(CalendarEvent event, EventWorkflowStep step) =>
    event.stepOverrides[step.id]?.skipped ?? false;
