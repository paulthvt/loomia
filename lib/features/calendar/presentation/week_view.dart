import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:loomia/core/ui/load_failed.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The month view's title: "November", with the year only when it isn't
/// [today]'s ("January 2027"), so a phone's title row holds it (#562).
String monthTitle(AppLocalizations l10n, DateTime month, DateTime today) =>
    (month.year == today.year
            ? DateFormat.LLLL(l10n.localeName)
            : DateFormat.yMMMM(l10n.localeName))
        .format(month);

/// The week (or 3 days) view's title: within one month the month once, in
/// the locale's order ("Nov 10–12", « 10–12 nov. »); across months both
/// ends with theirs ("Nov 30 – Dec 2"), with the year when the range
/// crosses one. `intl` has no range format: within a month, the locale's
/// own day-and-month pattern has its day field swapped for the range.
String weekTitle(AppLocalizations l10n, List<DateTime> week) {
  final first = week.first;
  final last = week.last;
  final locale = l10n.localeName;
  if (first.year == last.year && first.month == last.month) {
    // Quoted literals ('de' in Spanish) are the odd pieces: never touched.
    final pieces = DateFormat.MMMd(locale).pattern!.split("'");
    for (var i = 0; i < pieces.length; i += 2) {
      if (!pieces[i].contains('d')) continue;
      pieces[i] = pieces[i].replaceFirst(
        RegExp('d+'),
        "'${first.day}–${last.day}'",
      );
      break;
    }
    return DateFormat(pieces.join("'"), locale).format(last);
  }
  final format = first.year == last.year
      ? DateFormat.MMMd(locale)
      : DateFormat.yMMMd(locale);
  return l10n.calendarWeek(format.format(first), format.format(last));
}

/// What stands in for the events while they are not loaded: the failure
/// with Try again, or a spinner. Null once there is a list, which a failed
/// refresh keeps.
Widget? eventsNotLoaded(
  BuildContext context,
  AsyncValue<List<CalendarEvent>> events,
  VoidCallback onRetry,
) {
  if (events.value != null) return null;
  if (events.hasError) {
    return LoadFailed(
      offline: events.error == PeopleFailure.network,
      title: AppLocalizations.of(context).calendarLoadFailed,
      onRetry: onRetry,
    );
  }
  return const Center(child: CircularProgressIndicator());
}
