import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/ui/tag_chip.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/domain/tag.dart';
import 'package:loomia/features/contacts/presentation/people_copy.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Prospects · Customers · Team, each on or off: people in any stage on,
/// everyone when none is (#647). Then, with a [loyaltyLabel], an LRP chip
/// on or off, within the stages (#255).
class StageFilter extends StatelessWidget {
  const StageFilter({
    required this.value,
    required this.onChanged,
    this.loyaltyLabel,
    this.loyalty = false,
    this.onLoyaltyChanged,
    super.key,
  });

  final Set<Stage> value;
  final ValueChanged<Set<Stage>> onChanged;

  /// "LRP" or "Loyalty orders"; null hides the chip.
  final String? loyaltyLabel;
  final bool loyalty;
  final ValueChanged<bool>? onLoyaltyChanged;

  /// Whether [person] passes the filter set to [stages] (none: everyone),
  /// to people with an LRP when [loyalty], and to people with every one of
  /// [tags].
  static bool shows(
    Set<Stage> stages,
    Person person, {
    bool loyalty = false,
    Set<String> tags = const {},
  }) =>
      (stages.isEmpty || stages.contains(person.stage)) &&
      (!loyalty || person.loyaltySince != null) &&
      person.tagIds.containsAll(tags);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The chip's icon theme can't follow the selection: the glyph takes the
    // label's colour, picked or not, on the hero as on a sheet.
    final ink = ChipTheme.of(context).labelStyle?.color;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppTheme.chipRunSpacing(context),
      children: [
        for (final (stage, label) in [
          (Stage.prospect, l10n.contactsFilterProspects),
          (Stage.customer, l10n.contactsFilterCustomers),
          (Stage.team, l10n.contactsFilterTeam),
        ])
          FilterChip(
            avatar: IconTheme.merge(
              data: IconThemeData(
                color: WidgetStateProperty.resolveAs(ink, {
                  if (value.contains(stage)) WidgetState.selected,
                }),
              ),
              child: stageIcon(stage),
            ),
            // The selected fill says it's on; the icon stays.
            showCheckmark: false,
            label: Text(label),
            selected: value.contains(stage),
            onSelected: (on) =>
                onChanged(on ? {...value, stage} : value.difference({stage})),
          ),
        if (loyaltyLabel case final label?)
          FilterChip(
            label: Text(label),
            selected: loyalty,
            onSelected: onLoyaltyChanged,
          ),
      ],
    );
  }
}

/// The tag chips under the stage chips (#332), one per tag in [tags]' order,
/// each on or off, on the hero gradient. Several on: people with all of
/// them. A phone scrolls them sideways on one line; wider screens wrap them.
class TagFilter extends StatelessWidget {
  const TagFilter({
    required this.tags,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<Tag> tags;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final tag in tags)
        TagChip(
          label: tag.name,
          color: tag.color,
          selected: selected.contains(tag.id),
          onHero: true,
          onTap: () => onChanged(
            selected.contains(tag.id)
                ? selected.difference({tag.id})
                : {...selected, tag.id},
          ),
        ),
    ];
    if (!context.screenSize.isMobile) {
      // Tag chips have no padded target: the space is always theirs.
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: chips,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: AppSpacing.sm, children: chips),
    );
  }
}
