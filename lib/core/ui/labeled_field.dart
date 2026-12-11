import 'package:loomia/app/theme/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

/// A form field under its label, as in Figma: the label sits above the box
/// and never floats, since a moving label costs legibility. Screen readers
/// hear it as the field's name.
class LabeledField extends StatelessWidget {
  const LabeledField({
    required this.label,
    required this.child,
    this.info,
    super.key,
  });

  final String label;

  /// A tip behind an ⓘ after the label, shown on tap (#637).
  final String? info;

  /// The field, its decoration without a `labelText`.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).inputDecorationTheme.labelStyle;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          if (info case final info?)
            Row(
              spacing: AppSpacing.xs,
              children: [
                Text(label, style: labelStyle),
                Tooltip(
                  message: info,
                  triggerMode: TooltipTriggerMode.tap,
                  showDuration: const Duration(seconds: 5),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: labelStyle?.fontSize,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ],
            )
          else
            Text(label, style: labelStyle),
          child,
        ],
      ),
    );
  }
}
