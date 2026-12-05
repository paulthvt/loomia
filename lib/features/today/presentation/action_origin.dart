import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/l10n/app_localizations.dart';

/// Where [task] comes from (#607): who sent it, else the event it was
/// written from, by its title and day; null for one written by hand, or
/// when that event is gone.
String? taskOrigin(
  AppLocalizations l10n,
  Task task,
  Map<String, CalendarEvent> eventsById,
  DateTime today,
) {
  if (task.fromName case final from?) return l10n.taskFrom(from);
  return switch (eventsById[task.eventId]) {
    final event? => l10n.actionFromEvent(
      event.title,
      dayLabel(l10n, event.day, today),
    ),
    null => null,
  };
}
