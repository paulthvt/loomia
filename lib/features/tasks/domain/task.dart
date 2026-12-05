import 'package:loomia/core/repeat/repeat.dart';

export 'package:loomia/core/repeat/repeat.dart';

/// A task with a due date, open or done.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.note,
    required this.dueOn,
    required this.doneOn,
    required this.createdAt,
    this.repeat,
    this.dueTime,
    this.alert = true,
    this.eventId,
    this.fromName,
    this.personId,
  });

  final String id;
  final String title;
  final String? note;

  /// Local midnight.
  final DateTime dueOn;

  /// When marked done; null when open. Local midnight.
  final DateTime? doneOn;

  /// Creation timestamp.
  final DateTime createdAt;

  /// Null when it doesn't repeat. A done task keeps the rule it was ticked
  /// with; only an open one comes back.
  final Repeat? repeat;

  /// The time it is due at, a wall clock in the user's settings zone
  /// (#377); null: any time that day. A push goes at that time.
  final TaskTime? dueTime;

  /// The bell (#389): whether [dueTime] pushes. Unused without a time.
  final bool alert;

  /// The event this task follows up (#574), one of the owner's; null for a
  /// task of its own.
  final String? eventId;

  /// Who sent it (#574): the first name of the person they are connected
  /// with, as it was then; null for one's own task.
  final String? fromName;

  /// The contact it is about (#607, was a reminder): its tick goes in their
  /// history, and it shows under them. Null: about no one.
  final String? personId;

  bool get done => doneOn != null;

  /// Open and repeating: ticking it makes the next one.
  bool get repeats => repeat != null && !done;

  String get key => 'task:$id';
}

typedef TaskDraft = ({
  String title,
  String? note,
  DateTime dueOn,
  TaskTime? dueTime,
  bool alert,
  Repeat? repeat,
});

/// A wall-clock time of day, 24 h.
typedef TaskTime = ({int hour, int minute});

/// Open tasks due on or before [today]: oldest `dueOn` first; within a day,
/// those without a time ("any time"), then the timed ones by time (#377);
/// then `createdAt`.
List<Task> todayTasks(List<Task> tasks, DateTime today) =>
    tasks.where((t) => !t.done && !_after(t.dueOn, today)).toList()
      ..sort(_byDayThenTime);

/// Every task due on [day], open first, then as [todayTasks].
List<Task> tasksOn(List<Task> tasks, DateTime day) =>
    tasks.where((t) => _sameDay(t.dueOn, day)).toList()..sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      return _byDayThenTime(a, b);
    });

int _byDayThenTime(Task a, Task b) {
  final day = a.dueOn.compareTo(b.dueOn);
  if (day != 0) return day;
  final time = _minute(a.dueTime).compareTo(_minute(b.dueTime));
  return time != 0 ? time : a.createdAt.compareTo(b.createdAt);
}

/// No time sorts before 00:00.
int _minute(TaskTime? time) => time == null ? -1 : time.hour * 60 + time.minute;

/// Put off from [now] by [by], up to the next whole minute: the day and time
/// to save (#377). Past midnight, the next day.
({DateTime day, TaskTime time}) postponed(DateTime now, Duration by) {
  final later = now.add(by);
  final whole = DateTime(
    later.year,
    later.month,
    later.day,
    later.hour,
    later.minute,
  );
  final at = whole == later ? whole : whole.add(const Duration(minutes: 1));
  return (
    day: DateTime(at.year, at.month, at.day),
    time: (hour: at.hour, minute: at.minute),
  );
}

/// An open task whose time has passed or is under 15 minutes away: the
/// sheet offers to put it off.
bool alertNear(Task task, DateTime now) {
  final time = task.dueTime;
  if (task.done || time == null) return false;
  final at = DateTime(
    task.dueOn.year,
    task.dueOn.month,
    task.dueOn.day,
    time.hour,
    time.minute,
  );
  return now.isAfter(at.subtract(const Duration(minutes: 15)));
}

/// The open tasks about [personId], soonest first: by day, then time, then
/// creation.
List<Task> tasksAbout(List<Task> tasks, String personId) =>
    tasks.where((t) => t.personId == personId && !t.done).toList()
      ..sort(_byDayThenTime);

/// The follow-ups of event [eventId]: open first, then by `dueOn`, then
/// `createdAt`.
List<Task> followUpsOf(List<Task> tasks, String eventId) =>
    tasks.where((t) => t.eventId == eventId).toList()..sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final day = a.dueOn.compareTo(b.dueOn);
      return day != 0 ? day : a.createdAt.compareTo(b.createdAt);
    });

/// A new follow-up's day: the day after the event, or tomorrow when that is
/// already past.
DateTime followUpDay(DateTime eventDay, DateTime today) {
  final after = DateTime(eventDay.year, eventDay.month, eventDay.day + 1);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  return after.isAfter(tomorrow) ? after : tomorrow;
}

/// Open tasks grouped by due day.
Map<DateTime, int> openTasksPerDay(List<Task> tasks) {
  final counts = <DateTime, int>{};
  for (final task in tasks.where((t) => !t.done)) {
    final day = DateTime(task.dueOn.year, task.dueOn.month, task.dueOn.day);
    counts[day] = (counts[day] ?? 0) + 1;
  }
  return counts;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool _after(DateTime a, DateTime b) =>
    a.year > b.year ||
    (a.year == b.year && a.month > b.month) ||
    (a.year == b.year && a.month == b.month && a.day > b.day);
