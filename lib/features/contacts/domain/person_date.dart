enum DateKind { birthday, custom }

const List<int?> remindAheadChoices = [null, 0, 3, 7];
const int defaultRemindAhead = 3;

class PersonDate {
  const PersonDate({
    required this.id,
    required this.kind,
    this.label,
    required this.month,
    required this.day,
    this.year,
    this.remindAhead,
    this.checkedFor,
    this.laterUntil,
    required this.updatedAt,
  });

  final String id;
  final DateKind kind;
  final String? label;
  final int month;
  final int day;
  final int? year;
  final int? remindAhead;
  final DateTime? checkedFor;
  final DateTime? laterUntil;
  final String updatedAt; // raw, for undo
}

typedef PersonDateDraft = ({
  DateKind kind,
  String? label,
  int month,
  int day,
  int? year,
  int? remindAhead,
});

/// How a person's dates are sorted: by month, then day.
int byMonthDay(PersonDate a, PersonDate b) {
  final monthCmp = a.month.compareTo(b.month);
  return monthCmp != 0 ? monthCmp : a.day.compareTo(b.day);
}

/// The occurrence of a date in a given year, clamping Feb 29 to Feb 28 in
/// non-leap years.
DateTime occurrenceIn(PersonDate date, int year) {
  // Leap year: divisible by 4, except centuries unless divisible by 400
  final isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);

  if (date.month == 2 && date.day == 29 && !isLeap) {
    return DateTime(year, 2, 28);
  } else {
    return DateTime(year, date.month, date.day);
  }
}

/// The next occurrence on or after [from], local midnight.
DateTime nextOccurrence(PersonDate date, DateTime from) {
  final thisYear = occurrenceIn(date, from.year);
  if (!from.isAfter(thisYear)) {
    return thisYear;
  }
  return occurrenceIn(date, from.year + 1);
}

/// The Dart copy of `person_date_on` (#670): the occurrence to show on
/// [today], local midnight, or null when the date is not due. Returns the
/// occurrence (this year's if >= today and in range, else next year's) when:
/// remindAhead is not null, today >= occurrence - remindAhead,
/// checkedFor is distinct from occurrence, and laterUntil is null or
/// today >= laterUntil. supabase/tests/person_dates_test.sql pins the same cases.
DateTime? dateReminder(PersonDate date, DateTime today) {
  if (date.remindAhead == null) return null;

  final thisYear = occurrenceIn(date, today.year);
  final nextYear = occurrenceIn(date, today.year + 1);

  // Check if already checked for this year's occurrence
  if (date.checkedFor == thisYear &&
      today.isBefore(
        DateTime(
          nextYear.year,
          nextYear.month,
          nextYear.day - date.remindAhead!,
        ),
      )) {
    return null;
  }

  // Check if already checked for next year's occurrence
  if (date.checkedFor == nextYear) {
    return null;
  }

  // Check later_until
  if (date.laterUntil != null && today.isBefore(date.laterUntil!)) {
    return null;
  }

  // Check if today is in the reminder window for this year's occurrence
  final thisYearFrom = DateTime(
    thisYear.year,
    thisYear.month,
    thisYear.day - date.remindAhead!,
  );
  if (!today.isBefore(thisYearFrom) && !today.isAfter(thisYear)) {
    return thisYear;
  }

  // Check if today is in the reminder window for next year's occurrence
  final nextYearFrom = DateTime(
    nextYear.year,
    nextYear.month,
    nextYear.day - date.remindAhead!,
  );
  if (!today.isBefore(nextYearFrom)) {
    return nextYear;
  }

  return null;
}

/// Years at the occurrence, or null when the date has no year or the
/// occurrence is before the year.
int? yearsAt(PersonDate date, DateTime occurrence) {
  if (date.year == null) return null;
  final years = occurrence.year - date.year!;
  if (years < 1) return null;
  return years;
}
