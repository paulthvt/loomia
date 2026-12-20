import 'dart:math' as math;

import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/features/calendar/domain/dates_on.dart';
import 'package:loomia/features/calendar/presentation/event_row.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// "Birthday · Marie Dupont"; with [short], "Birthday · Marie".
String _title(AppLocalizations l10n, DayDate item, {bool short = false}) =>
    l10n.calendarDateTitle(
      dateName(l10n, item.date),
      short ? firstName(item.person) : item.person.name,
    );

/// A contact's date in a day's list (#670, Figma "Calendar — month, a
/// birthday on the 12th"): an [EventRow] in accent, "All day" where the
/// time goes, the age or years under the title. Opens the contact.
class CalendarDateRow extends StatelessWidget {
  const CalendarDateRow({
    required this.item,
    required this.day,
    required this.onTap,
    super.key,
  });

  /// As [EventRow]'s bar.
  static const double _bar = 3;

  final DayDate item;

  /// The day shown: the age is the one turned on it.
  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LoomiaColors.of(context);
    final l10n = AppLocalizations.of(context);
    final ink = colors.onAccentContainer;
    final years = dateYears(l10n, item.date, day);
    return LoomiaCard(
      color: colors.accentContainer,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.ms,
            children: [
              SizedBox(
                width: EventRow.timeWidth,
                // A long "All day" wraps between its words.
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.calendarAllDay,
                    style: theme.textTheme.labelLarge?.copyWith(color: ink),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: const SizedBox(width: _bar),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: AppSpacing.xs,
                  children: [
                    Text(
                      _title(l10n, item),
                      style: theme.textTheme.titleMedium?.copyWith(color: ink),
                    ),
                    if (years != null)
                      Text(
                        years,
                        style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A contact's date in a desktop month day or the desktop week's all-day
/// strip (#670): the accent chip, "Birthday · Marie Dupont", the first name
/// alone when [short] (a month day). Opens the contact.
class CalendarDateChip extends StatelessWidget {
  const CalendarDateChip({
    required this.item,
    required this.onTap,
    this.short = false,
    super.key,
  });

  final DayDate item;
  final VoidCallback onTap;
  final bool short;

  /// The height the chip takes at [width], its label wrapped as
  /// [LoomiaChip] wraps it.
  static double heightFor(
    BuildContext context,
    DayDate item,
    double width, {
    bool short = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: _title(AppLocalizations.of(context), item, short: short),
        style: AppTypography.caption,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(width - 2 * AppSpacing.sm, 0));
    final height = painter.height + 2 * AppSpacing.xs;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: LoomiaChip(
            label: _title(AppLocalizations.of(context), item, short: short),
            tone: ChipTone.accent,
          ),
        ),
      ),
    ),
  );
}
