import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_row.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The last block of an event's report (#574): the tasks agreed during the
/// meeting, each with its day, and Add a follow-up.
class FollowUpsBlock extends StatelessWidget {
  const FollowUpsBlock({
    required this.tasks,
    required this.onAdd,
    required this.onOpen,
    required this.onToggle,
    this.sent = const [],
    this.onRemoveSent,
    super.key,
  });

  final List<Task> tasks;
  final VoidCallback onAdd;
  final void Function(Task) onOpen;
  final void Function(Task) onToggle;

  /// What was sent to a connected teammate (#574): a record, no status.
  final List<SentFollowUp> sent;
  final void Function(SentFollowUp)? onRemoveSent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final now = today();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(
          l10n.eventFollowUps,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        // Each row is a card of its own, as on Today.
        for (final task in tasks)
          TaskRow(
            task: task,
            detail: dayLabel(l10n, task.dueOn, now),
            onOpen: () => onOpen(task),
            onToggle: () => onToggle(task),
          ),
        for (final item in sent)
          LoomiaCard(
            child: ListTile(
              leading: Icon(
                Icons.arrow_forward_rounded,
                color: LoomiaColors.of(context).textMuted,
              ),
              title: Text(item.title),
              subtitle: Text(
                l10n.followUpSentLine(
                  item.name,
                  dayLabel(l10n, item.dueOn, now),
                ),
              ),
              trailing: onRemoveSent == null
                  ? null
                  : IconButton(
                      tooltip: l10n.followUpRemoveSent,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => onRemoveSent!(item),
                    ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.eventAddFollowUp),
          ),
        ),
      ],
    );
  }
}
