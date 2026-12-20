import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:loomia/core/ui/loomia_chip.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// One entry of an [ActionItem]'s ⋯ menu; a null [onTap] shows it disabled.
typedef ActionMenuEntry = ({String label, VoidCallback? onTap});

/// The unit of Today — a suggestion, not a task (`docs/design/components.md` #12).
///
/// [reason] explains why the item is shown. Usually required (it makes the item
/// an offer instead of a demand, design principle #4); nullable only when the
/// context is already clear (e.g., a task the user created themselves).
class ActionItem extends StatelessWidget {
  const ActionItem({
    required this.name,
    this.reason,
    this.photoPath,
    this.title,
    this.icon,
    this.detail,
    this.detailIcon,
    this.chip,
    this.tag,
    this.onOpen,
    this.onResolve,
    this.resolveLabel,
    this.resolved = false,
    this.done = false,
    this.maxLines,
    this.actions,
    this.footer,
    this.menu,
    this.helpers,
    this.badge,
    this.tick = true,
    super.key,
  });

  final String name;
  final String? reason;

  /// The person's photo's Storage path; null shows initials.
  final String? photoPath;

  /// The first line; defaults to [name]. The avatar always reads [name].
  final String? title;

  /// Replaces the avatar where the person is already on screen (their own
  /// page): says what kind of item this is instead.
  final IconData? icon;

  /// Metadata under [reason], quieter than it: where the item comes from.
  final String? detail;

  /// Leads [detail]: what kind of source it names (a workflow's route).
  final IconData? detailIcon;

  /// Usually an accent chip, and only when a real date drives the item.
  final Widget? chip;

  /// A neutral chip right after the name: who the person is to the user
  /// (Prospect, Customer, Team).
  final Widget? tag;

  /// Opening the row opens the person.
  final VoidCallback? onOpen;

  /// Resolves in one tap; the caller slides the row out with `SlideSwap`.
  final VoidCallback? onResolve;

  /// Label of the resolve button. Defaults to the localized "Mark as done".
  final String? resolveLabel;

  /// The tick is in flight: the ring stays filled and takes no second tap.
  final bool resolved;

  /// Already resolved, and it stays on screen: the title struck through and
  /// muted, the ring filled; [onResolve] still takes a tap, to undo it.
  final bool done;

  /// Cuts the title and the reason, each, after this many lines with "…".
  /// Null lets them run.
  final int? maxLines;

  /// Buttons under the text, for an item resolved more than one way
  /// (Going, Followed up, Remove); replaces the ring.
  final List<Widget>? actions;

  /// One line of buttons under the avatar and the text, the card's full
  /// width (#670); replaces the ring too.
  final Widget? footer;

  /// The card's secondary choices, behind ⋯ left of the ring (Later,
  /// Remove). Empty or null shows no ⋯.
  final List<ActionMenuEntry>? menu;

  /// The helping actions under the text, natural width (Message, Plan).
  final List<Widget>? helpers;

  /// The stage badge on the avatar; not shown with [icon].
  final AvatarBadge? badge;

  /// False: the ring calls [onResolve] without drawing the check, for a ring
  /// that opens something (Catch up's history sheet).
  final bool tick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LoomiaColors.of(context);
    final chipWidget = chip;
    final label = resolveLabel ?? AppLocalizations.of(context).actionMarkAsDone;
    final entries = menu ?? const <ActionMenuEntry>[];
    // The legacy `actions` / `footer` replace the ring; `helpers` and
    // `menu` sit beside it.
    final showRing =
        onResolve != null &&
        (helpers != null ||
            menu != null ||
            (actions == null && footer == null));

    // The card's own hover: a hairline, not a wash (#572).
    return LoomiaCard(
      onTap: onOpen,
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.lg,
          horizontal: AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top-aligned: the avatar and the controls line up with the
            // title, not the card's centre (mockup 69559).
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon case final glyph?)
                  Container(
                    width: AvatarSize.row.diameter,
                    height: AvatarSize.row.diameter,
                    decoration: BoxDecoration(
                      color: colors.avatar,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      glyph,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  )
                else
                  PhotoAvatar(name: name, photoPath: photoPath, badge: badge),
                const SizedBox(width: AppSpacing.ms),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        spacing: AppSpacing.sm,
                        children: [
                          // Flexible, not Expanded: the tag sits right after
                          // the name instead of floating at the line's end.
                          Flexible(
                            child: Text(
                              title ?? name,
                              maxLines: maxLines,
                              overflow: maxLines == null
                                  ? null
                                  : TextOverflow.ellipsis,
                              style: done
                                  ? theme.textTheme.titleMedium?.copyWith(
                                      color: colors.textMuted,
                                      decoration: TextDecoration.lineThrough,
                                    )
                                  : theme.textTheme.titleMedium,
                            ),
                          ),
                          ?tag,
                        ],
                      ),
                      if (reason case final text?) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          text,
                          maxLines: maxLines,
                          overflow: maxLines == null
                              ? null
                              : TextOverflow.ellipsis,
                          // Ink, so what to do stands apart from the
                          // muted [detail] under it (#572).
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                      if (detail case final meta?) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          spacing: AppSpacing.xs,
                          children: [
                            if (detailIcon case final glyph?)
                              Icon(
                                glyph,
                                size: AppTypography.caption.fontSize,
                                color: colors.textMuted,
                              ),
                            Flexible(
                              child: Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (chipWidget != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        chipWidget,
                      ],
                      if (actions case final buttons?) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: buttons,
                        ),
                      ],
                      if (helpers case final buttons?) ...[
                        const SizedBox(height: AppSpacing.ms),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: buttons,
                        ),
                      ],
                    ],
                  ),
                ),
                if (showRing || entries.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Row(
                    spacing: AppSpacing.sm,
                    children: [
                      if (entries.isNotEmpty)
                        PopupMenuButton<VoidCallback?>(
                          tooltip: AppLocalizations.of(context).contactMore,
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (action) => action?.call(),
                          itemBuilder: (context) => [
                            for (final entry in entries)
                              PopupMenuItem(
                                value: entry.onTap,
                                enabled: entry.onTap != null,
                                child: Text(entry.label),
                              ),
                          ],
                        ),
                      if (showRing)
                        TickRing(
                          onPressed: resolved ? null : onResolve,
                          selected: resolved || done,
                          tooltip: label,
                          draws: tick,
                        )
                      else
                        // The ring's padded slot stays, so the ⋯ buttons
                        // line up down the list.
                        const SizedBox(width: kMinInteractiveDimension),
                    ],
                  ),
                ],
              ],
            ),
            if (footer case final buttons?) ...[
              const SizedBox(height: AppSpacing.sm),
              buttons,
            ],
          ],
        ),
      ),
    );
  }
}

/// The chip an [ActionItem] uses when a real date drives it — kept here so
/// the "accent means a date" rule lives next to its only caller. A contact's
/// next steps tone it by how near the date is (`dueChip`).
class DateChip extends StatelessWidget {
  const DateChip(this.label, {this.tone = ChipTone.accent, super.key});

  final String label;
  final ChipTone tone;

  @override
  Widget build(BuildContext context) =>
      LoomiaChip(label: label, tone: tone, icon: Icons.event_rounded);
}
