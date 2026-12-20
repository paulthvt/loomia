import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:material_ui/material_ui.dart';

/// The only structural divider in the product (`docs/design/components.md` #10):
/// no rules, no card headers, no chevrons — space and this header do all the
/// grouping (design principle #6).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.trailing,
    super.key,
  });

  final String title;
  final String? actionLabel;

  /// Null with an [actionLabel] set renders the label as a plain count.
  final VoidCallback? onAction;

  /// Before the action's label ("+ Add a reminder").
  final IconData? actionIcon;

  /// In place of the action: a menu, sized as the action is.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final label = actionLabel;

    return Padding(
      // The action's own height stands in for part of the gap.
      padding: EdgeInsets.only(
        bottom: (label != null && onAction != null) || trailing != null
            ? AppSpacing.xs
            : AppSpacing.ms,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppTypography.title.copyWith(color: scheme.onSurface),
            ),
          ),
          if (trailing case final trailing?)
            trailing
          else if (label != null)
            if (onAction == null)
              Text(
                label,
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              )
            else
              TextButton.icon(
                onPressed: onAction,
                icon: switch (actionIcon) {
                  final icon? => Icon(icon),
                  null => null,
                },
                style: AppTheme.sectionAction(context),
                label: Text(label),
              ),
        ],
      ),
    );
  }
}
