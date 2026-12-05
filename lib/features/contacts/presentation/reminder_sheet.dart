import 'package:intl/intl.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/workflows/domain/progress.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// When a reminder is due: Today (#486) · Tomorrow · In 3 days · In a week ·
/// In 2 weeks · Pick a day, and the day itself written under them. Used by the
/// task sheet and by Add a task in Log something.
class ReminderDayField extends StatelessWidget {
  const ReminderDayField({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;

  /// Local midnight.
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  static const List<int> _presets = [0, 1, 3, 7, 14];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = today();
    final preset = _presets
        .where((days) => addDays(now, days) == value)
        .firstOrNull;

    return LabeledField(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final days in _presets)
                ChoiceChip(
                  label: Text(switch (days) {
                    0 => l10n.reminderToday,
                    1 => l10n.reminderTomorrow,
                    7 || 14 => l10n.reminderInWeeks(days ~/ 7),
                    _ => l10n.reminderInDays(days),
                  }),
                  selected: preset == days,
                  onSelected: (_) => onChanged(addDays(now, days)),
                ),
              ChoiceChip(
                label: Text(l10n.reminderPickDay),
                selected: preset == null,
                onSelected: (_) async {
                  final day = await pickDay(
                    context,
                    initial: value.isBefore(now) ? now : value,
                    first: now,
                    last: addDays(now, 365 * 2),
                  );
                  if (day != null) onChanged(day);
                },
              ),
            ],
          ),
          Text(
            (value.year == now.year
                    ? DateFormat.MMMMEEEEd(l10n.localeName)
                    : DateFormat.yMMMMEEEEd(l10n.localeName))
                .format(value),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: LoomiaColors.of(context).textMuted),
          ),
        ],
      ),
    );
  }
}
