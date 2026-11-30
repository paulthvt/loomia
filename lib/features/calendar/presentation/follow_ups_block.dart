import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/pick_day.dart';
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
    super.key,
  });

  final List<Task> tasks;
  final VoidCallback onAdd;
  final void Function(Task) onOpen;
  final void Function(Task) onToggle;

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
        if (tasks.isNotEmpty)
          LoomiaCard(
            child: Column(
              children: [
                for (final (i, task) in tasks.indexed) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: AppSpacing.md,
                      endIndent: AppSpacing.md,
                    ),
                  TaskRow(
                    task: task,
                    detail: dayLabel(l10n, task.dueOn, now),
                    onOpen: () => onOpen(task),
                    onToggle: () => onToggle(task),
                  ),
                ],
              ],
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
