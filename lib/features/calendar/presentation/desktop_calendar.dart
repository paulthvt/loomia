import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/features/calendar/domain/calendar_event.dart';
import 'package:loomia/features/calendar/domain/dates_on.dart';
import 'package:loomia/features/calendar/domain/people_ahead.dart';
import 'package:loomia/features/calendar/domain/week_grid.dart';
import 'package:loomia/features/calendar/presentation/date_row.dart';
import 'package:loomia/features/calendar/presentation/event_row.dart';
import 'package:loomia/features/calendar/presentation/fit_words.dart';
import 'package:loomia/features/calendar/presentation/month_grid.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a day's popover, [anchor] being where it hangs from, in global
/// coordinates.
typedef OpenDay = void Function(DateTime day, Rect anchor);

/// [context]'s box, in global coordinates.
Rect _globalRect(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// One line of [style] at the device's text scale.
double _lineHeight(BuildContext context, TextStyle style) =>
    MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
    (style.height ?? 1);

/// Desktop month (Figma "Month B"): the weeks fill the card, ruled, each day
/// listing its contacts' dates, its tasks, then its events. A day opens its
/// popover; an event or a task opens itself, a date its contact.
class DesktopMonth extends StatelessWidget {
  const DesktopMonth({
    required this.month,
    required this.days,
    required this.events,
    required this.selected,
    required this.today,
    required this.onOpen,
    required this.onDay,
    this.tasks = const [],
    this.onOpenTask,
    this.people = const PeopleAhead.none(),
    this.onOpenPerson,
    this.now,
    super.key,
  });

  /// The 1st of the month shown.
  final DateTime month;

  /// Whole weeks, as `monthDays`.
  final List<DateTime> days;
  final List<CalendarEvent> events;

  /// Every task; each shows on its due day, done ones struck through.
  final List<Task> tasks;

  /// Who is due when (#378): "N people" at the top of a day, under their
  /// dates on it (#670).
  final PeopleAhead people;

  /// A date's chip: its contact's page.
  final void Function(Person person)? onOpenPerson;
  final DateTime selected;
  final DateTime today;
  final void Function(CalendarEvent event) onOpen;
  final void Function(Task task)? onOpenTask;
  final OpenDay onDay;

  /// What its chips are over by (#516).
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final weekday = DateFormat.E(Localizations.localeOf(context).toString());
    final byDay = <DateTime, List<CalendarEvent>>{};
    for (final event in byStart(events)) {
      (byDay[event.day] ??= []).add(event);
    }
    const week = DateTime.daysPerWeek;
    return LoomiaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Each day says its full date already.
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                children: [
                  for (final day in days.take(week))
                    Expanded(
                      child: Text(
                        weekday.format(day).toUpperCase(),
                        textAlign: TextAlign.center,
                        style: AppTypography.overline.copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          for (var start = 0; start < days.length; start += week)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, day)
                      in days.sublist(start, start + week).indexed)
                    Expanded(
                      child: _MonthCell(
                        day: day,
                        first: index == 0,
                        inMonth: day.month == month.month,
                        selected: day == selected,
                        today: day == today,
                        events: byDay[day] ?? const [],
                        tasks: tasksOn(tasks, day),
                        people: people.count(day),
                        dates: datesOn(people.people, day),
                        onOpenPerson: onOpenPerson,
                        onOpen: onOpen,
                        onOpenTask: onOpenTask,
                        onDay: onDay,
                        now: now,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A day of [DesktopMonth]: its number (a filled badge today), then as many
/// of its dates, tasks and events as fit, in that order, then "+N more". Tinted when selected, sunken when
/// it belongs to the month before or after.
class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.day,
    required this.first,
    required this.inMonth,
    required this.selected,
    required this.today,
    required this.events,
    required this.tasks,
    required this.onOpen,
    required this.onOpenTask,
    required this.onDay,
    this.people = 0,
    this.dates = const [],
    this.onOpenPerson,
    this.now,
  });

  static const double _badge = 26;
  static const double _gap = 2;

  final DateTime day;

  /// The week's first day: no rule on its start side, the card has one.
  final bool first;
  final bool inMonth;
  final bool selected;
  final bool today;
  final List<CalendarEvent> events;

  /// The day's tasks, open first.
  final List<Task> tasks;

  /// People due that day (#378): the first line, counted in "+N more".
  final int people;

  /// Contacts' dates that day (#670): before everything else.
  final List<DayDate> dates;
  final void Function(Person person)? onOpenPerson;
  final void Function(CalendarEvent event) onOpen;
  final void Function(Task task)? onOpenTask;
  final OpenDay onDay;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = LoomiaColors.of(context);
    final l10n = AppLocalizations.of(context);
    final chips = <(double Function(double width), Widget)>[
      for (final item in dates)
        (
          (width) => CalendarDateChip.heightFor(
            context,
            item,
            day,
            width,
            short: true,
          ),
          CalendarDateChip(
            item: item,
            day: day,
            short: true,
            onTap: switch (onOpenPerson) {
              final open? => () => open(item.person),
              null => null,
            },
          ),
        ),
      if (people > 0)
        (
          (width) => CalendarPeopleLine.heightFor(context, people, width),
          // The day's label says it already.
          ExcludeSemantics(child: CalendarPeopleLine(count: people)),
        ),
      for (final task in tasks)
        (
          (width) => MonthTaskChip.heightFor(context, task, width),
          MonthTaskChip(task: task, onTap: () => onOpenTask?.call(task)),
        ),
      for (final event in events)
        (
          (width) => MonthEventChip.heightFor(context, event, width),
          MonthEventChip(event: event, now: now, onTap: () => onOpen(event)),
        ),
    ];
    final rule = BorderSide(color: colors.borderSubtle);
    final more = theme.textTheme.labelSmall?.copyWith(
      color: colors.primaryText,
    );
    final number = today
        ? theme.textTheme.labelMedium?.copyWith(color: scheme.onPrimary)
        : theme.textTheme.bodySmall?.copyWith(
            color: inMonth ? scheme.onSurface : colors.textMuted,
          );

    return Material(
      color: selected
          ? scheme.primaryContainer
          : inMonth
          ? Colors.transparent
          : colors.surfaceSunken,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: BorderDirectional(
            top: rule,
            start: first ? BorderSide.none : rule,
          ),
        ),
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          label: daySemantics(
            l10n,
            day,
            events.length,
            tasks.where((task) => !task.done).length,
            people,
            dates: [for (final item in dates) dateTitle(l10n, item)],
          ),
          child: InkWell(
            onTap: () => onDay(day, _globalRect(context)),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  ExcludeSemantics(
                    child: Center(
                      child: Container(
                        width: _badge,
                        height: _badge,
                        alignment: Alignment.center,
                        decoration: today
                            ? BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                              )
                            : null,
                        child: Text('${day.day}', style: number),
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final heights = [
                          for (final (height, _) in chips)
                            height(box.maxWidth) + _gap,
                        ];
                        final shown = chipsThatFit(
                          heights,
                          _lineHeight(context, more ?? AppTypography.caption),
                          box.maxHeight,
                        );
                        // Measured to fit; the clip only absorbs rounding.
                        return ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            maxHeight: double.infinity,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: _gap,
                              children: [
                                for (final (_, chip) in chips.take(shown)) chip,
                                if (shown < chips.length)
                                  ExcludeSemantics(
                                    child: Text(
                                      l10n.calendarMoreEvents(
                                        chips.length - shown,
                                      ),
                                      style: more,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An event inside a desktop month day (Figma `MonthEventChip`): a bar, its
/// start time, its title on up to two lines. Done: greyed.
class MonthEventChip extends StatelessWidget {
  const MonthEventChip({
    required this.event,
    required this.onTap,
    this.now,
    super.key,
  });

  static const double _bar = 2;
  static const double _vertical = 3;
  static const int _titleLines = 2;

  final CalendarEvent event;
  final VoidCallback onTap;

  /// Once the event is over by it, or done, the chip steps back (#516).
  final DateTime? now;

  static TextStyle? _timeStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall;

  static TextStyle? _titleStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall
          ?.copyWith(fontWeight: FontWeight.w700);

  /// The height a chip for [event] takes at [width].
  static double heightFor(
    BuildContext context,
    CalendarEvent event,
    double width,
  ) {
    final text = width - _bar - AppSpacing.sm - AppSpacing.xs;
    return 2 * _vertical +
        textHeight(
          context,
          timeLabel(context, event.startsAt),
          _timeStyle(context),
          text,
        ) +
        textHeight(
          context,
          event.title,
          _titleStyle(context),
          text,
          maxLines: _titleLines,
        );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final at = now;
    final done = event.done || (at != null && event.isOver(at));
    final bar = eventInk(context, event).ink;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              top: _vertical,
              bottom: _vertical,
              end: AppSpacing.xs,
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: done ? bar.withValues(alpha: eventOverBar) : bar,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: const SizedBox(width: _bar),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          timeLabel(context, event.startsAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _timeStyle(context),
                        ),
                        Text(
                          event.title,
                          maxLines: _titleLines,
                          overflow: TextOverflow.ellipsis,
                          style: _titleStyle(context)?.copyWith(
                            color: done
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "5 people" at the top of a desktop month day or in the desktop week's
/// strip (#378, Figma "CalendarPeopleLine"): muted, no ring, no bar,
/// quieter than a task or an event. [onTap] opens the day; in a month cell
/// the cell takes the tap.
class CalendarPeopleLine extends StatelessWidget {
  const CalendarPeopleLine({required this.count, this.onTap, super.key});

  static const double _vertical = 3;

  final int count;
  final VoidCallback? onTap;

  static TextStyle? _style(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: LoomiaColors.of(context).textMuted);

  /// The height the line takes at [width].
  static double heightFor(BuildContext context, int count, double width) =>
      2 * _vertical +
      textHeight(
        context,
        AppLocalizations.of(context).calendarPeopleLine(count),
        _style(context),
        width - 2 * AppSpacing.xs,
      );

  @override
  Widget build(BuildContext context) {
    final line = Padding(
      padding: const EdgeInsets.symmetric(
        vertical: _vertical,
        horizontal: AppSpacing.xs,
      ),
      child: Text(
        AppLocalizations.of(context).calendarPeopleLine(count),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _style(context),
      ),
    );
    final tap = onTap;
    return tap == null
        ? line
        : InkWell(
            onTap: tap,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            child: line,
          );
  }
}

/// A task inside a desktop month day or the desktop week's strip, sized and
/// set as [MonthEventChip]: a hollow ring (the mobile month's hollow dot),
/// its title on one line. Done: struck through and muted.
class MonthTaskChip extends StatelessWidget {
  const MonthTaskChip({
    required this.task,
    required this.onTap,
    this.showTime = true,
    super.key,
  });

  static const double _ring = 6;
  static const double _stroke = 1.5;
  static const double _vertical = MonthEventChip._vertical;

  final Task task;
  final VoidCallback onTap;

  /// Before the title of a timed task (#377): "14:00 · Call the supplier".
  /// Off on the week's hour grid, where the block's place says it.
  final bool showTime;

  static TextStyle? _titleStyle(BuildContext context) =>
      MonthEventChip._titleStyle(context);

  /// The hollow ring, in [color].
  static Widget ring(Color color) => Container(
    width: _ring,
    height: _ring,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: _stroke),
    ),
  );

  static String _label(BuildContext context, Task task, bool showTime) =>
      switch (task.dueTime) {
        final time? when showTime =>
          AppLocalizations.of(context).calendarShortEvent(
            timeLabel(context, DateTime(2000, 1, 1, time.hour, time.minute)),
            task.title,
          ),
        _ => task.title,
      };

  /// The height a chip for [task] takes at [width]: one line.
  static double heightFor(BuildContext context, Task task, double width) =>
      2 * _vertical +
      textHeight(
        context,
        _label(context, task, true),
        _titleStyle(context),
        width - _ring - AppSpacing.sm - AppSpacing.xs,
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = LoomiaColors.of(context);
    final done = task.done;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              top: _vertical,
              bottom: _vertical,
              end: AppSpacing.xs,
            ),
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                ring(done ? colors.textMuted : scheme.primary),
                Expanded(
                  child: Text(
                    _label(context, task, showTime),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _titleStyle(context)?.copyWith(
                      color: done ? colors.textMuted : scheme.onSurface,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop week (Figma "Week B"): the 7 days on an hour grid, events placed
/// at their start and as tall as they last, overlapping ones side by side.
/// The selected column is tinted, today's has a line at [now]. A week with
/// tasks has a strip under the headings: each day's, as in the month.
///
/// On a phone (#448) the same grid shows 3 days ([hourHeight], opened at
/// [scrollToMinute]) or the week with the selected column wide ([focus]),
/// its cards title only ([compact]).
class WeekGrid extends StatelessWidget {
  const WeekGrid({
    required this.days,
    required this.events,
    required this.selected,
    required this.today,
    required this.onOpen,
    required this.onDay,
    this.tasks = const [],
    this.onOpenTask,
    this.now,
    this.people = const PeopleAhead.none(),
    this.onOpenPerson,
    this.compact = false,
    this.focus = false,
    this.gutter = 72,
    this.minHour = 40,
    this.hourHeight,
    this.scrollToMinute,
    this.onSelect,
    this.scrolls = true,
    this.bottomInset = 0,
    this.square = false,
    super.key,
  }) : assert(scrolls || hourHeight != null, 'no own scroll needs an hour');

  /// Edge to edge on a phone (#624): the card's corners go, its width to
  /// the columns.
  final bool square;

  /// A [focus] week's selected column, as a share of the columns' width.
  static const double _focusShare = 0.25;

  /// Under this, the six others would be too thin: equal columns.
  static const double _leastNarrow = 32;

  /// Below this, equal columns give way to [focus]'s wide one.
  static const double _focusUnder = 90;

  /// The most of the window the task strip takes; past it, it scrolls.
  static const double _maxStrip = 1 / 3;

  /// A [compact] column under this is narrow: numbers and whole words.
  static const double _wideColumn = 60;

  /// The week's 7 days, as `weekDays`.
  final List<DateTime> days;
  final List<CalendarEvent> events;

  /// Every task; each shows on its due day, done ones struck through.
  final List<Task> tasks;
  final void Function(Task task)? onOpenTask;
  final DateTime selected;
  final DateTime today;

  /// Where the now line goes; none without it.
  final DateTime? now;

  /// Who is due when (#378): "N people" in the strip, above the tasks; on a
  /// [compact] grid beside them, or, in a narrow column, when there are none.
  /// Their dates (#670) top the strip, not on a [compact] grid: its day's
  /// sheet shows them.
  final PeopleAhead people;

  /// A date's chip: its contact's page.
  final void Function(Person person)? onOpenPerson;
  final void Function(CalendarEvent event) onOpen;

  /// A heading's tap, and a column's when there is no [onSelect].
  final OpenDay onDay;

  /// Cards show their title only: the hour axis gives the time. The strip
  /// is one line: each day's open tasks counted, opening the day (#448).
  final bool compact;

  /// When equal columns would be under 90 dp, the selected day's takes a
  /// quarter of the width, the others share the rest.
  final bool focus;

  /// The hour labels' width: wider than the Figma's 56 by default, for
  /// "10:00 AM" in 12-hour locales.
  final double gutter;

  /// Below this an hour gets, the grid scrolls instead of shrinking.
  final double minHour;

  /// A fixed hour height; none fits the hours to the height, down to
  /// [minHour].
  final double? hourHeight;

  /// Opens scrolled so an hour before this minute of the day is at the top.
  final int? scrollToMinute;

  /// A tap on an empty part of a column; none opens the day, as [onDay].
  final ValueChanged<DateTime>? onSelect;

  /// False: the hours take their full height, in a scroll around the grid
  /// (a phone on its side); needs [hourHeight].
  final bool scrolls;

  /// Room under the hours, so the last one scrolls (or, fitting the height,
  /// ends) clear of what floats over the grid (a phone's add button).
  final double bottomInset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final available = box.maxWidth - gutter;
      // A share, not a fixed narrow width (#624): the six others keep
      // ~47 dp on a 411 wide phone, ~41 on a 360 one.
      final wide = available * _focusShare;
      final narrowWidth = (available - wide) / (days.length - 1);
      final focusing =
          focus &&
          days.contains(selected) &&
          available / days.length < _focusUnder &&
          narrowWidth >= _leastNarrow;
      final duration = context.motion(AppMotion.medium);
      Widget cell(DateTime day, Widget child) => focusing
          ? AnimatedContainer(
              duration: duration,
              curve: AppMotion.standard,
              width: day == selected ? wide : narrowWidth,
              child: child,
            )
          : Expanded(child: child);
      return _grid(
        context,
        cell,
        narrow: (day) =>
            compact &&
            (focusing
                ? day != selected || wide < _wideColumn
                : available / days.length < _wideColumn),
      );
    },
  );

  Widget _grid(
    BuildContext context,
    Widget Function(DateTime day, Widget child) cell, {
    required bool Function(DateTime day) narrow,
  }) {
    final colors = LoomiaColors.of(context);
    final week = [
      for (final event in events)
        if (days.contains(event.day)) event,
    ];
    final weekTasks = [for (final day in days) tasksOn(tasks, day)];
    // A timed task goes on the hour grid (#377); the strip keeps the rest.
    final untimed = [
      for (final day in weekTasks) [...day.where((t) => t.dueTime == null)],
    ];
    final timed = [
      for (final day in weekTasks) [...day.where((t) => t.dueTime != null)],
    ];
    final due = [for (final day in days) people.count(day)];
    final dates = [for (final day in days) datesOn(people.people, day)];
    final range = hourRange(week, [
      for (final day in timed)
        for (final task in day) taskSpan(task.dueTime!),
    ]);
    final hours = range.last - range.first;
    // A phone's narrow gutter: the hour alone ("8 AM", "08 h", "14" in
    // 24-hour), smaller.
    final hourStyle =
        (compact ? AppTypography.micro : Theme.of(context).textTheme.labelSmall)
            ?.copyWith(color: colors.textMuted);
    final locale = Localizations.localeOf(context).toString();
    final hourOnly = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.H(locale)
        : DateFormat.j(locale);
    return LoomiaCard(
      square: square,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(width: gutter),
                for (final (index, day) in days.indexed)
                  cell(
                    day,
                    _ColumnHeader(
                      day: day,
                      selected: day == selected,
                      today: day == today,
                      count: eventsOn(week, day).length,
                      open: weekTasks[index].where((t) => !t.done).length,
                      people: due[index],
                      dates: [
                        for (final item in dates[index])
                          dateTitle(AppLocalizations.of(context), item),
                      ],
                      onDay: onDay,
                      compact: compact,
                    ),
                  ),
              ],
            ),
          ),
          if (compact)
            _compactStrip(context, cell, untimed, due, narrow)
          else if (untimed.any((day) => day.isNotEmpty) ||
              due.any((n) => n > 0) ||
              dates.any((day) => day.isNotEmpty))
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * _maxStrip,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: gutter),
                    for (final (index, day) in untimed.indexed)
                      cell(
                        days[index],
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: _MonthCell._gap,
                            children: [
                              for (final item in dates[index])
                                CalendarDateChip(
                                  item: item,
                                  day: days[index],
                                  onTap: switch (onOpenPerson) {
                                    final open? => () => open(item.person),
                                    null => null,
                                  },
                                ),
                              if (due[index] > 0)
                                Builder(
                                  builder: (line) => CalendarPeopleLine(
                                    count: due[index],
                                    onTap: () =>
                                        onDay(days[index], _globalRect(line)),
                                  ),
                                ),
                              for (final task in day)
                                MonthTaskChip(
                                  task: task,
                                  onTap: () => onOpenTask?.call(task),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          _fill(
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.borderSubtle)),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final hour =
                      hourHeight ??
                      math.max(minHour, (box.maxHeight - bottomInset) / hours);
                  final grid = SizedBox(
                    height: hour * hours,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: gutter,
                          child: ExcludeSemantics(
                            child: Stack(
                              children: [
                                for (var h = range.first; h < range.last; h++)
                                  PositionedDirectional(
                                    top: (h - range.first) * hour,
                                    // "10 AM" needs 28.4 of the 32.
                                    end: compact
                                        ? AppSpacing.xs / 2
                                        : AppSpacing.sm,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: AppSpacing.xs,
                                      ),
                                      // A large font: scaled to the
                                      // gutter, not cut (#562).
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth:
                                              gutter -
                                              (compact
                                                  ? AppSpacing.xs / 2
                                                  : AppSpacing.sm),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment:
                                              AlignmentDirectional.centerEnd,
                                          child: Text(
                                            compact
                                                ? hourOnly.format(
                                                    DateTime(2000, 1, 1, h),
                                                  )
                                                : timeLabel(
                                                    context,
                                                    DateTime(2000, 1, 1, h),
                                                  ),
                                            style: hourStyle,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        for (final (index, day) in days.indexed)
                          cell(
                            day,
                            _DayColumn(
                              day: day,
                              events: eventsOn(week, day),
                              tasks: timed[index],
                              onOpenTask: onOpenTask,
                              firstHour: range.first,
                              hours: hours,
                              hour: hour,
                              selected: day == selected,
                              now: day == today ? now : null,
                              onOpen: onOpen,
                              onDay: onDay,
                              onSelect: onSelect,
                              compact: compact,
                              narrow: narrow(day),
                            ),
                          ),
                      ],
                    ),
                  );
                  if (!scrolls) return grid;
                  final at = scrollToMinute;
                  final padding = EdgeInsets.only(bottom: bottomInset);
                  if (at == null) {
                    return SingleChildScrollView(padding: padding, child: grid);
                  }
                  final top = (at - 60 - range.first * 60) / 60 * hour;
                  return _OpenedAt(
                    // Events loading later move the first hour or the
                    // earliest start: open again. Not on today's minute,
                    // which moves on with each rebuild.
                    key: ValueKey((
                      range.first,
                      days.contains(today) ? null : at,
                    )),
                    padding: padding,
                    offset: top.clamp(
                      0,
                      math.max(0, hour * hours + bottomInset - box.maxHeight),
                    ),
                    child: grid,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fill(Widget child) => scrolls ? Expanded(child: child) : child;

  /// [compact]'s strip, one line whatever the day holds: [_StripCounts],
  /// open tasks only.
  Widget _compactStrip(
    BuildContext context,
    Widget Function(DateTime day, Widget child) cell,
    List<List<Task>> untimed,
    List<int> due,
    bool Function(DateTime day) narrow,
  ) {
    final open = [for (final day in untimed) day.where((t) => !t.done).length];
    if (!open.any((n) => n > 0) && !due.any((n) => n > 0)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: gutter),
          for (final (index, day) in days.indexed)
            cell(
              day,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: open[index] == 0 && due[index] == 0
                    ? const SizedBox.shrink()
                    : Builder(
                        builder: (line) => _StripCounts(
                          tasks: open[index],
                          // A narrow column holds one: tasks first.
                          people: narrow(day) && open[index] > 0
                              ? 0
                              : due[index],
                          narrow: narrow(day),
                          onTap: () => onDay(day, _globalRect(line)),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A phone grid's strip, one day (#448): a ring and the open [tasks]
/// counted, a people icon and the [people] due counted, one tap opening the
/// day. Alone and with room ("2 tasks", "5 people"), in words; together or
/// [narrow], the numbers. Read in words either way.
class _StripCounts extends StatelessWidget {
  const _StripCounts({
    required this.tasks,
    required this.people,
    required this.narrow,
    required this.onTap,
  });

  final int tasks;
  final int people;
  final bool narrow;
  final VoidCallback onTap;

  static bool _fits(
    BuildContext context,
    String text,
    TextStyle? style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout(maxWidth: math.max(width, 0));
    final fits = !painter.didExceedMaxLines && painter.width <= width;
    painter.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final taskStyle = MonthTaskChip._titleStyle(context)
        ?.copyWith(color: scheme.onSurface);
    final peopleStyle = CalendarPeopleLine._style(context);
    final taskWords = l10n.calendarOpenTasks(tasks);
    final peopleWords = l10n.calendarPeopleLine(people);
    Widget item(String label, Widget? mark, String text, TextStyle? style) =>
        Flexible(
          child: Semantics(
            label: label,
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                ?mark,
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ],
            ),
          ),
        );
    return MergeSemantics(
      child: Semantics(
        button: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: MonthTaskChip._vertical,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final alone = (tasks > 0) != (people > 0) && !narrow;
                final words =
                    alone &&
                    (tasks > 0
                        ? _fits(
                            context,
                            taskWords,
                            taskStyle,
                            box.maxWidth - MonthTaskChip._ring - AppSpacing.xs,
                          )
                        : _fits(
                            context,
                            peopleWords,
                            peopleStyle,
                            box.maxWidth,
                          ));
                return Row(
                  spacing: AppSpacing.sm,
                  children: [
                    if (tasks > 0)
                      item(
                        taskWords,
                        MonthTaskChip.ring(scheme.primary),
                        words ? taskWords : '$tasks',
                        taskStyle,
                      ),
                    if (people > 0)
                      item(
                        l10n.calendarPeopleSummary(people),
                        words
                            ? null
                            : Icon(
                                Icons.people_outline_rounded,
                                size: peopleStyle?.fontSize,
                                color: peopleStyle?.color,
                              ),
                        words ? peopleWords : '$people',
                        peopleStyle,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A week column's heading: weekday, then the date in a circle, ringed
/// today; on a phone ([compact]) in a smaller circle. Opens the day.
class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader({
    required this.day,
    required this.selected,
    required this.today,
    required this.count,
    required this.open,
    required this.onDay,
    this.people = 0,
    this.dates = const [],
    this.compact = false,
  });

  static const double _circle = 36;
  static const double _compactCircle = 28;
  static const double _ring = 1.5;

  final bool compact;

  final DateTime day;
  final bool selected;
  final bool today;
  final int count;

  /// Open tasks due that day.
  final int open;

  /// People due that day (#378).
  final int people;

  /// Contacts' dates that day (#670), read after the rest.
  final List<String> dates;
  final OpenDay onDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = LoomiaColors.of(context);
    final weekday = DateFormat.E(Localizations.localeOf(context).toString());
    final ring = BorderSide(color: scheme.primary, width: _ring);
    final number = today
        ? theme.textTheme.labelLarge?.copyWith(color: colors.primaryText)
        : theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface);
    final weekdayStyle = theme.textTheme.labelSmall?.copyWith(
      color: colors.textMuted,
    );
    // A phone (#624): the same two lines in a smaller circle, so every
    // column's heading is one size; scaled down only past a 40 dp column.
    final circle = compact ? _compactCircle : _circle;
    final Widget heading = Column(
      spacing: compact ? AppSpacing.xs / 2 : AppSpacing.xs,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(weekday.format(day), style: weekdayStyle, maxLines: 1),
        ),
        Container(
          width: circle,
          height: circle,
          alignment: Alignment.center,
          decoration: today
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(ring),
                )
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${day.day}', style: number, maxLines: 1),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      selected: selected,
      label: daySemantics(
        AppLocalizations.of(context),
        day,
        count,
        open,
        people,
        dates: dates,
      ),
      excludeSemantics: true,
      onTap: () => onDay(day, _globalRect(context)),
      child: InkWell(
        onTap: () => onDay(day, _globalRect(context)),
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: heading,
      ),
    );
  }
}

/// One day of [WeekGrid]: hour rules, its events placed by time, the now
/// line. Anywhere but an event opens the day's popover, hung from the top.
class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.events,
    required this.tasks,
    required this.onOpenTask,
    required this.firstHour,
    required this.hours,
    required this.hour,
    required this.selected,
    required this.now,
    required this.onOpen,
    required this.onDay,
    this.onSelect,
    this.compact = false,
    this.narrow = false,
  });

  /// Between a card and its column's edges, and between lanes.
  static const double _inset = 3;
  static const double _nowLine = 2;
  static const double _nowDot = 8;

  final DateTime day;
  final List<CalendarEvent> events;

  /// The day's timed tasks (#377), each a [taskBlock] at its time.
  final List<Task> tasks;
  final void Function(Task task)? onOpenTask;
  final int firstHour;
  final int hours;

  /// One hour's height.
  final double hour;
  final bool selected;
  final DateTime? now;
  final void Function(CalendarEvent event) onOpen;
  final OpenDay onDay;

  /// A tap off the cards, instead of [onDay].
  final ValueChanged<DateTime>? onSelect;

  /// [_WeekCard.compact].
  final bool compact;

  /// [_WeekCard.narrow].
  final bool narrow;

  double _y(int minute) => (minute - firstHour * 60) / 60 * hour;

  static Span _span(Object item) => switch (item) {
    final CalendarEvent event => (
      start: startMinute(event),
      end: endMinute(event),
    ),
    final Task task => taskSpan(task.dueTime!),
    _ => (start: 0, end: 0),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = LoomiaColors.of(context);
    final rule = colors.borderSubtle;
    final at = now;
    final nowMinute = at == null ? null : at.hour * 60 + at.minute;
    final showNow =
        nowMinute != null &&
        nowMinute >= firstHour * 60 &&
        nowMinute <= (firstHour + hours) * 60;
    final minCard = _WeekCard.minHeight(context);
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: rule)),
        ),
        child: InkWell(
          // The day's own button is its heading; this is the same, by mouse.
          excludeFromSemantics: true,
          canRequestFocus: false,
          onTap: () {
            final select = onSelect;
            if (select != null) return select(day);
            final column = _globalRect(context);
            onDay(day, Rect.fromLTWH(column.left, column.top, column.width, 0));
          },
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth - 2 * _inset;
              double cardWidth(int lanes) =>
                  width / lanes - (lanes > 1 ? 2 : 0);
              // A phone card under 60 dp, its column's or a shared lane:
              // the narrow form (#448).
              bool thin(int lanes) =>
                  narrow || compact && cardWidth(lanes) < WeekGrid._wideColumn;
              void openDay() {
                final column = _globalRect(context);
                onDay(
                  day,
                  Rect.fromLTWH(column.left, column.top, column.width, 0),
                );
              }

              final placed = placeInLanes<Object>([...events, ...tasks], _span);
              // A phone's overlaps too thin for side by side (#562): one
              // count over their time, opening the day.
              final crowded = <int, List<Span>>{};
              for (final item in placed) {
                if (compact && item.lanes > 1 && thin(item.lanes)) {
                  (crowded[item.run] ??= []).add(_span(item.item));
                }
              }
              return Stack(
                children: [
                  for (var i = 1; i < hours; i++)
                    Positioned(
                      top: i * hour,
                      left: 0,
                      right: 0,
                      height: 1,
                      child: ColoredBox(color: rule),
                    ),
                  for (final spans in crowded.values)
                    Positioned(
                      top: _y(spans.map((s) => s.start).reduce(math.min)) + 1,
                      height: math.max(
                        _y(spans.map((s) => s.end).reduce(math.max)) -
                            _y(spans.map((s) => s.start).reduce(math.min)) -
                            2,
                        minCard,
                      ),
                      left: _inset,
                      width: width,
                      child: _CrowdedCount(count: spans.length, onTap: openDay),
                    ),
                  for (final item in placed)
                    if (!crowded.containsKey(item.run) || item.lanes == 1)
                      Positioned(
                        top: _y(_span(item.item).start) + 1,
                        height: math.max(
                          _y(_span(item.item).end) -
                              _y(_span(item.item).start) -
                              2,
                          minCard,
                        ),
                        left: _inset + item.lane * width / item.lanes,
                        width: cardWidth(item.lanes),
                        child: switch (item.item) {
                          final Task task => _WeekTask(
                            task: task,
                            onTap: () => onOpenTask?.call(task),
                            narrow: thin(item.lanes),
                          ),
                          final event as CalendarEvent => _WeekCard(
                            event: event,
                            onTap: () => onOpen(event),
                            now: now,
                            compact: compact,
                            narrow: thin(item.lanes),
                            onTooNarrow: compact ? openDay : null,
                          ),
                        },
                      ),
                  if (showNow) ...[
                    Positioned(
                      top: _y(nowMinute) - _nowLine / 2,
                      left: 0,
                      right: 0,
                      height: _nowLine,
                      child: IgnorePointer(
                        child: ColoredBox(color: scheme.primary),
                      ),
                    ),
                    PositionedDirectional(
                      top: _y(nowMinute) - _nowDot / 2,
                      start: 0,
                      width: _nowDot,
                      height: _nowDot,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A timed task on the desktop week's hour grid (#377): a card like
/// [_WeekCard] around a [MonthTaskChip], its title only. In a [narrow]
/// phone column (#448): no ring, the title in whole words, dashed around.
class _WeekTask extends StatelessWidget {
  const _WeekTask({
    required this.task,
    required this.onTap,
    this.narrow = false,
  });

  final Task task;
  final VoidCallback onTap;
  final bool narrow;

  @override
  Widget build(BuildContext context) => narrow
      ? Semantics(
          button: true,
          label: task.title,
          // Struck through on screen; read as ticked.
          checked: task.done ? true : null,
          excludeSemantics: true,
          onTap: onTap,
          child: CustomPaint(
            foregroundPainter: DashedBorderPainter(
              color: LoomiaColors.of(context).borderStrong,
              radius: AppRadii.sm,
            ),
            child: Material(
              color: LoomiaColors.of(context).surfaceDefault,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: _WeekCard._vertical,
                  ),
                  child: LayoutBuilder(
                    builder: (context, box) => _WeekCard._title(
                      context,
                      task.title,
                      box,
                      task.done ? LoomiaColors.of(context).textMuted : null,
                      narrow: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        )
      : Material(
          color: LoomiaColors.of(context).surfaceDefault,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: MonthTaskChip(task: task, onTap: onTap, showTime: false),
            ),
          ),
        );
}

/// A phone column's overlapping events and tasks, too thin side by side
/// (#562): one outlined block over their time, the count at its top. A tap
/// opens the day, where each reads in full.
class _CrowdedCount extends StatelessWidget {
  const _CrowdedCount({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    return Semantics(
      container: true,
      button: true,
      label: AppLocalizations.of(context).calendarAtSameTime(count),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceDefault,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          side: BorderSide(color: colors.borderStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: _WeekCard._vertical,
              ),
              child: Text(
                '$count',
                maxLines: 1,
                style: AppTypography.micro.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A desktop week card: time and title, a start bar while upcoming; done,
/// outlined and muted. Too short for both lines: "14:00 · Team check-in".
///
/// [compact] (a phone, #448): the title only, read with its times; in a
/// [narrow] column, at 10 px, wrapped by letter.
class _WeekCard extends StatelessWidget {
  const _WeekCard({
    required this.event,
    required this.onTap,
    this.now,
    this.compact = false,
    this.narrow = false,
    this.onTooNarrow,
  });

  static const double _bar = 3;
  static const double _vertical = AppSpacing.xs / 2;

  final CalendarEvent event;
  final VoidCallback onTap;
  final bool compact;
  final bool narrow;

  /// [narrow] and its title doesn't fit whole: the card shows it cut, and a
  /// tap calls this instead (the phone's day sheet, #562).
  final VoidCallback? onTooNarrow;

  /// Once the event is over by it, or done, the card steps back.
  final DateTime? now;

  static TextStyle _timeStyle(BuildContext context) =>
      (Theme.of(context).textTheme.labelSmall ?? AppTypography.caption)
          .copyWith(fontWeight: FontWeight.w700);

  static TextStyle _titleStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelMedium ?? AppTypography.label;

  /// [compact]'s title alone, on as many lines as the card holds; [narrow],
  /// at 10 px and whole words. Its semantics are the card's label.
  static Widget _title(
    BuildContext context,
    String title,
    BoxConstraints box,
    Color? ink, {
    required bool narrow,
    VoidCallback? onTooNarrow,
  }) {
    final style =
        (narrow
                ? AppTypography.micro
                : Theme.of(context).textTheme.labelSmall ??
                      AppTypography.caption)
            .copyWith(color: ink);
    final lines = math.max(
      1,
      (box.maxHeight / _lineHeight(context, style)).floor(),
    );
    // Whole words on a wide card; a narrow one (#624) wraps its title by
    // letter, as Google does, rather than showing nothing.
    final fitted = fitWords(
      title,
      style: style,
      width: box.maxWidth,
      maxLines: lines,
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
    );
    final text = ExcludeSemantics(
      child: Text(
        narrow ? title : fitted,
        maxLines: lines,
        overflow: narrow ? TextOverflow.clip : TextOverflow.ellipsis,
        style: style,
      ),
    );
    // Cut (#562): a tap opens the day, where it reads in full. Read aloud,
    // it is still the card, which opens the event.
    if (onTooNarrow case final open? when narrow && fitted != title) {
      return InkWell(
        onTap: open,
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: SizedBox.expand(child: text),
      );
    }
    return text;
  }

  /// The one-line card's height.
  static double minHeight(BuildContext context) =>
      2 * _vertical + _lineHeight(context, _timeStyle(context));

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    // Quiet once over, as the lists (#451), or done; tinted in its type's
    // colour until then (#516).
    final at = now;
    final quiet = event.done || (at != null && event.isOver(at));
    final type = eventInk(context, event);
    final ink = quiet ? scheme.onSurfaceVariant : null;
    final time = timeLabel(context, event.startsAt);
    final timeStyle = _timeStyle(context).copyWith(color: ink);
    final titleStyle = _titleStyle(context).copyWith(color: ink);
    final ends = event.endsAt ?? event.startsAt.add(shownWithoutEnd);
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: compact
            ? AppLocalizations.of(context).calendarCardSemantics(
                event.title,
                time,
                timeLabel(context, ends),
              )
            : null,
        child: Material(
          color: quiet ? colors.surfaceDefault : type.container,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            side: quiet
                ? BorderSide(color: colors.borderSubtle)
                : event.color == null
                ? BorderSide.none
                : BorderSide(
                    color: type.ink.withValues(alpha: eventCardOutline),
                  ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(
                    color: quiet
                        ? type.ink.withValues(alpha: eventOverBar)
                        : type.ink,
                    width: _bar,
                  ),
                ),
              ),
              // A 40 dp column's title needs every point it can get.
              padding: EdgeInsets.symmetric(
                horizontal: narrow ? 0 : AppSpacing.sm,
                vertical: _vertical,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  if (compact) {
                    return _title(
                      context,
                      event.title,
                      box,
                      ink,
                      narrow: narrow,
                      onTooNarrow: onTooNarrow,
                    );
                  }
                  final lines =
                      ((box.maxHeight - _lineHeight(context, timeStyle)) /
                              _lineHeight(context, titleStyle))
                          .floor();
                  if (lines < 1) {
                    return Text(
                      AppLocalizations.of(context)
                          .calendarShortEvent(time, event.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: timeStyle,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(time, maxLines: 1, style: timeStyle),
                      Flexible(
                        child: Text(
                          event.title,
                          maxLines: lines,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dashed outline of [radius]: the timeline's free time, a narrow phone
/// column's timed task.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({required this.color, required this.radius});

  static const double _strokeWidth = 1.0;
  static const double _dashWidth = 4.0;
  static const double _dashSpace = 4.0;

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    final pathMetrics = path.computeMetrics();

    for (final metric in pathMetrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final start = metric.getTangentForOffset(distance)!.position;
        distance += _dashWidth;
        final end = metric.getTangentForOffset(distance)!.position;
        canvas.drawLine(start, end, paint);
        distance += _dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color || radius != oldDelegate.radius;
}

/// [child] in a vertical scroll that opens at [offset].
class _OpenedAt extends StatefulWidget {
  const _OpenedAt({
    required this.offset,
    super.key,
    required this.padding,
    required this.child,
  });

  final double offset;
  final EdgeInsets padding;
  final Widget child;

  @override
  State<_OpenedAt> createState() => _OpenedAtState();
}

class _OpenedAtState extends State<_OpenedAt> {
  late final _controller = ScrollController(initialScrollOffset: widget.offset);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _controller,
    padding: widget.padding,
    child: widget.child,
  );
}

/// Shows [builder]'s content in a popover hung under [anchor] (above it when
/// there is no room below), kept inside the window: a modal route, so focus
/// moves in, Escape or a click outside closes it, and focus returns.
Future<void> showDayPopover(
  BuildContext context, {
  required Rect anchor,
  required String label,
  required WidgetBuilder builder,
}) => showDialog<void>(
  context: context,
  barrierColor: Colors.transparent,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  builder: (popover) => CustomSingleChildLayout(
    delegate: _Hung(anchor),
    child: _Popover(label: label, child: builder(popover)),
  ),
);

class _Popover extends StatelessWidget {
  const _Popover({required this.label, required this.child});

  static const double width = 340;

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: colors.borderSubtle),
          boxShadow: AppElevation.overlay,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Places the popover under [anchor], centred on it, or above it when it
/// doesn't fit below; never closer than a margin to the window's edges.
class _Hung extends SingleChildLayoutDelegate {
  _Hung(this.anchor);

  static const double _gap = AppSpacing.xs;
  static const double _margin = AppSpacing.md;

  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          constraints.maxWidth - 2 * _margin,
          constraints.maxHeight - 2 * _margin,
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = anchor.bottom + _gap;
    final above = anchor.top - _gap - child.height;
    final top = below + child.height <= size.height - _margin
        ? below
        : math.max(above, _margin);
    final left = (anchor.center.dx - child.width / 2)
        .clamp(_margin, math.max(_margin, size.width - _margin - child.width))
        .toDouble();
    return Offset(left, math.min(top, size.height - _margin - child.height));
  }

  @override
  bool shouldRelayout(_Hung old) => old.anchor != anchor;
}
