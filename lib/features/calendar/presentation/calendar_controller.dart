import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/calendar/data/event_repository.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/event_report.dart';
import 'package:loomia/features/calendar/domain/month_grid.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/presentation/history_controller.dart';
import 'package:loomia/features/contacts/presentation/people_controller.dart';

/// One account's events, `eventsProvider(account?.email)`, earliest first.
/// Keyed by account for the same reason as `peopleProvider`. No automatic
/// retry: a failed load shows its error with Try again.
final eventsProvider =
    AsyncNotifierProvider.family<
      EventsController,
      List<CalendarEvent>,
      String?
    >(EventsController.new, retry: (error, _) => null);

class EventsController extends AsyncNotifier<List<CalendarEvent>> {
  EventsController(this.owner);

  /// The email of the account; null when signed out.
  final String? owner;

  @override
  Future<List<CalendarEvent>> build() async {
    final repository = ref.watch(eventRepositoryProvider);
    if (owner == null) return const [];
    // A tick that lands while this reads may be missing from its answer: a
    // patch on the way means the answer is older, so it reads again.
    while (true) {
      final seen = state.value;
      final events = await repository.list(today());
      if (identical(seen, state.value)) return events;
    }
  }

  /// Saves a new event; the calendar shows it without a reload. Throws
  /// `PeopleFailure`, and then the list stays as it was.
  Future<CalendarEvent> add(EventDraft draft) async {
    final event = await ref.read(eventRepositoryProvider).add(draft);
    _put(event);
    return event;
  }

  /// Saves a series repeating by [rule] in [zone], then reloads: Postgres
  /// generates the occurrences. Resolves to the first one. Without
  /// [copyNotes], the draft's notes go on that first one only (#495).
  /// Throws `PeopleFailure`.
  Future<CalendarEvent> addRepeating(
    EventDraft draft,
    RepeatRule rule,
    String zone, {
    bool copyNotes = true,
  }) async {
    final firstOnly = !copyNotes && draft.notes != null;
    final id = await ref
        .read(eventRepositoryProvider)
        .addSeries(firstOnly ? _withoutNotes(draft) : draft, rule, zone);
    await _reload();
    final first = (state.value ?? const <CalendarEvent>[])
        .where((event) => event.series?.id == id)
        .firstOrNull;
    // The series saved, the reload failed: the list says so.
    if (first == null) throw PeopleFailure.network;
    return firstOnly ? save(first.id, draft) : first;
  }

  /// Saves [id] as [draft]. Throws `PeopleFailure`.
  Future<CalendarEvent> save(String id, EventDraft draft) async {
    final event = await ref.read(eventRepositoryProvider).update(id, draft);
    _put(event);
    return event;
  }

  /// Throws `PeopleFailure`, and then the event stays.
  Future<void> remove(String id) async {
    await ref.read(eventRepositoryProvider).remove(id);
    if (!ref.mounted) return;
    state = AsyncData([
      for (final event in state.value ?? const <CalendarEvent>[])
        if (event.id != id) event,
    ]);
  }

  /// Saves the single event [id] as [draft], then makes it the first
  /// occurrence of a series repeating by [rule] in [zone] (#299). Resolves
  /// to it, reloaded. Without [copyNotes], its notes stay on it alone: the
  /// series starts without them (#495). Throws `PeopleFailure`.
  Future<CalendarEvent> repeat(
    String id,
    EventDraft draft,
    RepeatRule rule,
    String zone, {
    bool copyNotes = true,
  }) async {
    final firstOnly = !copyNotes && draft.notes != null;
    final repository = ref.read(eventRepositoryProvider);
    // ponytail: two updates around repeat_event, which copies the event's
    // notes into the series; a p_copy_notes parameter if the extra write bites.
    await repository.update(id, firstOnly ? _withoutNotes(draft) : draft);
    await repository.repeat(id, rule, zone);
    if (firstOnly) await repository.update(id, draft);
    return _reloadTo(id);
  }

  /// "This and following events" on Save (#299): the occurrence [id], the
  /// not done ones after it and their series become [draft] repeating by
  /// [rule]. Resolves to the event in its place, which a new rule or day
  /// generates again. Throws `PeopleFailure`.
  Future<CalendarEvent> saveFollowing(
    String id,
    EventDraft draft,
    RepeatRule rule,
  ) async {
    final now = await ref
        .read(eventRepositoryProvider)
        .updateSeries(id, draft, rule, today());
    return _reloadTo(now);
  }

  /// "This and following events" on Delete (#299): the series ends before
  /// the occurrence [id]. Throws `PeopleFailure`.
  Future<void> endSeries(String id) async {
    await ref.read(eventRepositoryProvider).endSeries(id);
    await _reload();
  }

  Future<CalendarEvent> _reloadTo(String id) async {
    await _reload();
    final event = (state.value ?? const <CalendarEvent>[])
        .where((event) => event.id == id)
        .firstOrNull;
    // Saved, the reload failed: the list says so.
    return event ?? (throw PeopleFailure.network);
  }

  /// Throws `PeopleFailure`, and then nobody is added. [following], on an
  /// occurrence: they join it, the not done ones after it, and the series.
  Future<void> invite(
    String eventId,
    Iterable<String> personIds,
    DateTime on, {
    bool following = false,
  }) async {
    final repository = ref.read(eventRepositoryProvider);
    await (following
        ? repository.setSeriesPeople(eventId, add: personIds)
        : repository.invite(eventId, personIds, on));
    await _reload();
  }

  Future<void> setGoing(String eventId, String personId) async {
    await ref.read(eventRepositoryProvider).setGoing(eventId, personId);
    await _reload();
  }

  Future<void> followedUp(String eventId, String personId, DateTime on) async {
    await ref.read(eventRepositoryProvider).followedUp(eventId, personId, on);
    await _reload();
  }

  Future<void> followUpLater(
    String eventId,
    String personId,
    DateTime day,
  ) async {
    await ref
        .read(eventRepositoryProvider)
        .followUpLater(eventId, personId, day);
    await _reload();
  }

  /// [following] as for [invite].
  Future<void> uninvite(
    String eventId,
    String personId, {
    bool following = false,
  }) async {
    final repository = ref.read(eventRepositoryProvider);
    await (following
        ? repository.setSeriesPeople(eventId, remove: [personId])
        : repository.uninvite(eventId, personId));
    await _reload();
  }

  /// Marks it done with who was there and what changed for them. Their
  /// stages, workflows and histories move with it, so the book and any open
  /// history reload too. Throws `PeopleFailure`. Already done on another
  /// device is not a failure: the events reload and show it done.
  Future<void> close(
    String eventId,
    List<There> there,
    Iterable<String> inviteNext,
    DateTime today,
  ) async {
    try {
      await ref
          .read(eventRepositoryProvider)
          .close(eventId, there, inviteNext, today);
    } on PeopleFailure {
      ref.invalidateSelf();
      rethrow;
    } on EventDone {
      // Who came and what changed is in the book already, from that close.
    }
    if (!ref.mounted) return;
    ref
      ..invalidate(peopleProvider(owner))
      ..invalidate(historyProvider);
    await _reload();
  }

  Future<void> tick(String eventId, String stepId, DateTime on) async {
    await ref.read(eventRepositoryProvider).tick(eventId, stepId, on);
    await _reload();
  }

  /// [stepId]'s own day, title or skip on [eventId] only.
  Future<void> setStepOverride(
    String eventId,
    String stepId, {
    DateTime? dueOn,
    String? label,
    bool skipped = false,
  }) async {
    await ref
        .read(eventRepositoryProvider)
        .setStepOverride(
          eventId,
          stepId,
          dueOn: dueOn,
          label: label,
          skipped: skipped,
        );
    await _reload();
  }

  Future<void> untick(String eventId, String stepId) async {
    await ref.read(eventRepositoryProvider).untick(eventId, stepId);
    await _reload();
  }

  /// Saves the report for [eventId], normalised, and updates the event in
  /// state without a full reload. Throws `PeopleFailure`.
  Future<void> saveReport(String eventId, List<ReportEntry> entries) async {
    final normalised = normaliseReport(entries);
    await ref.read(eventRepositoryProvider).saveReport(eventId, normalised);
    if (!ref.mounted) return;
    final event = (state.value ?? const <CalendarEvent>[])
        .where((e) => e.id == eventId)
        .firstOrNull;
    if (event != null) {
      _put(event.withReport(normalised));
    }
  }

  /// The embed is the truth for attendance: read it again.
  Future<void> _reload() async {
    if (!ref.mounted) return;
    ref.invalidateSelf();
    try {
      await future;
    } on PeopleFailure {
      // The change landed; the list shows its own load error.
    }
  }

  void _put(CalendarEvent saved) {
    if (!ref.mounted) return;
    state = AsyncData(
      byStart([
        for (final event in state.value ?? const <CalendarEvent>[])
          if (event.id != saved.id) event,
        saved,
      ]),
    );
  }
}

/// The Calendar's views.
enum CalendarMode { month, threeDays, week }

/// The view, the month the grid shows (its 1st) and the selected day, both
/// local midnights. In week view, [month] is the selected day's. [from] is the
/// first day of the 3-day page; equals [day] outside 3 days mode.
typedef CalendarSelection = ({
  CalendarMode mode,
  DateTime month,
  DateTime day,
  DateTime from,
});

/// The days shown in the calendar grid. 3 days mode: [from] to [from]+2.
/// Week mode: the 7 days of [day]'s week. Month mode: whole weeks of [month].
List<DateTime> shownDays(CalendarSelection s, int firstDayOfWeek) {
  switch (s.mode) {
    case CalendarMode.threeDays:
      return [
        for (var i = 0; i < 3; i++)
          DateTime(s.from.year, s.from.month, s.from.day + i),
      ];
    case CalendarMode.week:
    case CalendarMode.month:
      return weekDays(s.day, firstDayOfWeek);
  }
}

/// Calendar days between [a] and [b], counting from midnight to midnight.
/// Across DST changes, local midnights are 23 h or 25 h apart, so
/// a.difference(b).inDays gives 0 when it should be 1. UTC day arithmetic
/// avoids this.
int _calendarDays(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays;

/// The day [delta] pages away from [from]'s. Month view: that month's 1st,
/// or [today] in the current month. Week view: the same weekday, or
/// [today] in the current week, weeks starting on [firstDayOfWeek] (0 is
/// Sunday). 3 days view: same offset from the new [from], or [today] when the
/// new page shows it. Calendar dates, never 24-hour steps.
DateTime shiftedDay(
  CalendarSelection from,
  int delta,
  DateTime today,
  int firstDayOfWeek,
) {
  switch (from.mode) {
    case CalendarMode.month:
      final month = DateTime(from.month.year, from.month.month + delta);
      return month.year == today.year && month.month == today.month
          ? today
          : month;
    case CalendarMode.threeDays:
      final newFrom = DateTime(
        from.from.year,
        from.from.month,
        from.from.day + 3 * delta,
      );
      final offset = _calendarDays(from.day, from.from);
      final newDay = DateTime(
        newFrom.year,
        newFrom.month,
        newFrom.day + offset,
      );
      // If today is in the new page, select it.
      final todayOffset = _calendarDays(today, newFrom);
      return todayOffset >= 0 && todayOffset < 3 ? today : newDay;
    case CalendarMode.week:
      final day = from.day;
      final moved = DateTime(day.year, day.month, day.day + 7 * delta);
      return weekDays(moved, firstDayOfWeek).first ==
              weekDays(today, firstDayOfWeek).first
          ? today
          : moved;
  }
}

/// What the Calendar shows. UI state: not per account, and it resets on
/// restart, to today in the view last picked (#592).
final calendarSelectionProvider =
    NotifierProvider<CalendarSelector, CalendarSelection>(CalendarSelector.new);

/// The phone month folded into the selected day's week (#561). UI state
/// beside the selection: a mode change and a restart open it again.
final monthFoldedProvider = NotifierProvider<MonthFolded, bool>(
  MonthFolded.new,
);

class MonthFolded extends Notifier<bool> {
  @override
  bool build() => false;

  // ignore: use_setters_to_change_properties
  void set(bool folded) => state = folded;
}

class CalendarSelector extends Notifier<CalendarSelection> {
  /// Read, not watched: saving the view updates the account, which must not
  /// send the calendar back to today.
  @override
  CalendarSelection build() => _on(
    today(),
    CalendarMode.values.asNameMap()[ref.read(accountProvider)?.calendarView] ??
        CalendarMode.month,
  );

  static CalendarSelection _on(
    DateTime day,
    CalendarMode mode, {
    DateTime? from,
  }) => (
    mode: mode,
    month: DateTime(day.year, day.month),
    day: day,
    from: from ?? day,
  );

  /// A day of a neighbouring month shows that month. In 3 days mode, keeps
  /// [from] when [day] is within the page.
  void select(DateTime day) {
    if (state.mode == CalendarMode.threeDays) {
      final offset = _calendarDays(day, state.from);
      state = offset >= 0 && offset < 3
          ? _on(day, state.mode, from: state.from)
          : _on(day, state.mode);
    } else {
      state = _on(day, state.mode);
    }
  }

  /// Month, 3 days, or week; the selected day stays. Month opens unfolded.
  /// A new view is saved for the next start; best effort, a failed save
  /// only opens the old one then.
  void setMode(CalendarMode mode) {
    ref.read(monthFoldedProvider.notifier).set(false);
    if (mode != state.mode) {
      ref.read(authRepositoryProvider).updateCalendarView(mode.name).ignore();
    }
    state = _on(state.day, mode);
  }

  /// The page [delta] away: see [shiftedDay]. The folded month (#561) pages
  /// by weeks, with the Week view's rule.
  void shift(int delta, {int firstDayOfWeek = 0}) {
    if (state.mode == CalendarMode.month && ref.read(monthFoldedProvider)) {
      final asWeek = (
        mode: CalendarMode.week,
        month: state.month,
        day: state.day,
        from: state.from,
      );
      select(shiftedDay(asWeek, delta, today(), firstDayOfWeek));
      return;
    }
    if (state.mode == CalendarMode.threeDays) {
      final newFrom = DateTime(
        state.from.year,
        state.from.month,
        state.from.day + 3 * delta,
      );
      final offset = _calendarDays(state.day, state.from);
      final newDay = DateTime(
        newFrom.year,
        newFrom.month,
        newFrom.day + offset,
      );
      // If today is in the new page, select it.
      final now = today();
      final todayOffset = _calendarDays(now, newFrom);
      state = todayOffset >= 0 && todayOffset < 3
          ? _on(now, state.mode, from: newFrom)
          : _on(newDay, state.mode, from: newFrom);
    } else {
      select(shiftedDay(state, delta, today(), firstDayOfWeek));
    }
  }

  /// [month] (its 1st) with its 1st selected, or today when it is the
  /// current month.
  void showMonth(DateTime month) {
    final now = today();
    select(month.year == now.year && month.month == now.month ? now : month);
  }

  /// Today; in 3 days, a page starting on it, even when it already shows.
  void toToday() => state = _on(today(), state.mode);
}

EventDraft _withoutNotes(EventDraft draft) => (
  title: draft.title,
  startsAt: draft.startsAt,
  endsAt: draft.endsAt,
  place: draft.place,
  link: draft.link,
  notes: null,
  eventWorkflowId: draft.eventWorkflowId,
);
