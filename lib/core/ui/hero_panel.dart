import 'dart:ui' show ImageFilter;

import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:loomia/core/ui/collapsing_hero.dart';
import 'package:loomia/core/ui/loomia_top_bar.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:material_ui/material_ui.dart';

/// Hero panel shape: screen-top paints under the status bar with bottom-only
/// rounded corners; band has all corners rounded (desktop).
enum HeroShape {
  /// Full width, bottom corners rounded, pads content by status bar height.
  screenTop,

  /// All corners rounded (desktop, panes).
  band,
}

/// Gradient header panel with white text/icons. Wraps its children in a column
/// with the given gap.
class HeroPanel extends StatelessWidget {
  const HeroPanel({
    required this.children,
    this.shape = HeroShape.screenTop,
    this.gap = AppSpacing.lg,
    this.padding = defaultPadding,
    this.frost = 0,
    this.blur = false,
    super.key,
  });

  /// From 0, opaque, to 1: the gradient turns translucent over a blur of
  /// what is under it (a collapsed hero over its list, #657), with [blur].
  final double frost;

  /// The blur under [frost], on or off, never inserted: the panel's
  /// widgets stay mounted (a focused search keeps its keyboard).
  final bool blur;

  /// Around the children; a screen-top panel adds the status bar's height.
  static const EdgeInsets defaultPadding = EdgeInsets.fromLTRB(
    AppSpacing.lg,
    AppSpacing.md,
    AppSpacing.lg,
    AppSpacing.lg,
  );

  final List<Widget> children;
  final HeroShape shape;
  final double gap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final statusBarPadding = MediaQuery.paddingOf(context).top;

    final borderRadius = shape == HeroShape.screenTop
        ? const BorderRadius.vertical(bottom: Radius.circular(AppRadii.hero))
        : BorderRadius.circular(AppRadii.hero);

    final effectivePadding = shape == HeroShape.screenTop
        ? padding.add(EdgeInsets.only(top: statusBarPadding))
        : padding;

    final panel = DecoratedBox(
      decoration: BoxDecoration(
        gradient: frost == 0
            ? colors.heroGradient
            : colors.heroGradient.withOpacity(
                1 - (1 - AppElevation.heroFrostOpacity) * frost,
              ),
        borderRadius: borderRadius,
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.onHero),
        child: IconTheme.merge(
          data: IconThemeData(color: colors.onHero),
          // A Material for the children's ink: without it, an InkWell's
          // splash paints on the Scaffold, under the gradient.
          child: Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: effectivePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i < children.length - 1) SizedBox(height: gap),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: blur ? Clip.antiAlias : Clip.none,
      child: BackdropFilter(
        enabled: blur,
        filter: ImageFilter.blur(
          sigmaX: AppElevation.frostBlur,
          sigmaY: AppElevation.frostBlur,
        ),
        child: panel,
      ),
    );
  }
}

/// Card on hero gradient: white surface with deeper shadow, resets text/icon
/// colours to onSurface.
class HeroCard extends StatelessWidget {
  const HeroCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: AppTheme.heroCard(context),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: scheme.onSurface),
        child: IconTheme.merge(
          data: IconThemeData(color: scheme.onSurface),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Icon button on hero gradient: 44px circle with translucent white fill.
class HeroIconButton extends StatelessWidget {
  const HeroIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Its look, for an icon button that is not this one (the back button).
  static ButtonStyle styleOf(BuildContext context) {
    final colors = LoomiaColors.of(context);
    return IconButton.styleFrom(
      backgroundColor: colors.heroFill,
      foregroundColor: colors.onHero,
      fixedSize: const Size.square(44),
      minimumSize: const Size.square(44),
      shape: const CircleBorder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      style: styleOf(context),
    );
  }
}

/// The hero of a detail screen (an event, a task): back when [onBack] is
/// set, then edit and delete, the title, and its [lines]. A band on
/// desktop, where it heads a pane.
class DetailHero extends StatelessWidget {
  const DetailHero({
    required this.title,
    required this.editTooltip,
    required this.onEdit,
    required this.deleteTooltip,
    required this.onDelete,
    required this.lines,
    this.onBack,
    this.band = false,
    super.key,
  });

  final String title;
  final String editTooltip;
  final VoidCallback onEdit;
  final String deleteTooltip;
  final VoidCallback onDelete;
  final List<Widget> lines;
  final VoidCallback? onBack;
  final bool band;

  /// Back, then edit and delete; with [title] between them once collapsed.
  Widget _bar(BuildContext context, {Widget? title}) {
    final back = onBack;
    return Row(
      spacing: AppSpacing.sm,
      children: [
        if (back != null)
          BackButton(onPressed: back, style: HeroIconButton.styleOf(context)),
        if (title != null) Expanded(child: title) else const Spacer(),
        HeroIconButton(
          icon: Icons.edit_rounded,
          tooltip: editTooltip,
          onPressed: onEdit,
        ),
        HeroIconButton(
          icon: Icons.delete_rounded,
          tooltip: deleteTooltip,
          onPressed: onDelete,
        ),
      ],
    );
  }

  Widget _title(BuildContext context) => Text(
    title,
    style: AppTypography.headline.copyWith(
      color: LoomiaColors.of(context).onHero,
    ),
  );

  /// A phone's or a tablet's page: this hero over [children]. On a phone
  /// it shrinks to one bar as they scroll (#664), back, the title, edit and
  /// delete; the lines slide away under it. A tablet's scrolls away whole,
  /// in the same tree: a rotation keeps what [children] hold.
  Widget collapsing(List<Widget> children) => Builder(
    builder: (context) => NotificationListener<Notification>(
      // A phone's bar covers the status bar itself: a StatusBarScrim
      // around the screen would frost the gradient.
      onNotification: context.screenSize.isMobile
          ? StatusBarScrim.hidesScroll
          : (_) => false,
      child: CustomScrollView(
        slivers: [
          CollapsingHero(
            collapses: context.screenSize.isMobile,
            expanded: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [_bar(context), _title(context)],
            ),
            collapsed: _bar(
              context,
              title: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleLarge.copyWith(
                    color: LoomiaColors.of(context).onHero,
                  ),
                ),
              ),
            ),
            below: lines.isEmpty
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: lines,
                  ),
            belowGap: AppSpacing.md,
            body: SliverPadding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              sliver: SliverList.list(children: children),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return HeroPanel(
      shape: band ? HeroShape.band : HeroShape.screenTop,
      gap: AppSpacing.md,
      children: [
        _bar(context),
        _title(context),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lines),
      ],
    );
  }
}

/// An icon and a line on the hero. With [onTap], the line reads as a link,
/// underlined.
class HeroLine extends StatelessWidget {
  const HeroLine({
    required this.icon,
    required this.text,
    this.onTap,
    this.trailing,
    this.singleLine = false,
    super.key,
  });

  final Widget icon;
  final String text;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final onHero = LoomiaColors.of(context).onHero;
    final tap = onTap;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        spacing: AppSpacing.ms,
        children: [
          icon,
          Expanded(
            child: Text(
              text,
              maxLines: singleLine ? 1 : null,
              overflow: singleLine ? TextOverflow.ellipsis : null,
              style: AppTypography.bodyLarge.copyWith(
                color: onHero,
                decoration: tap == null ? null : TextDecoration.underline,
                decorationColor: onHero,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return tap == null
        ? row
        : Semantics(
            container: true,
            link: true,
            child: InkWell(onTap: tap, child: row),
          );
  }
}

/// A white pill on the hero that is not a button (the task's bell): [icon],
/// then [label] when there is one.
class HeroBadge extends StatelessWidget {
  const HeroBadge({required this.icon, this.label, super.key});

  final Widget icon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final text = label;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.onHero,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: IconTheme.merge(
          data: IconThemeData(color: colors.onHeroFill, size: 18),
          // One node for a screen reader: the icon's label, then the text.
          child: MergeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                icon,
                if (text != null)
                  Text(
                    text,
                    style: AppTypography.labelLarge.copyWith(
                      color: colors.onHeroFill,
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

/// "• TODAY" on the amber tint: the label of a white card on the hero.
class HeroEyebrow extends StatelessWidget {
  const HeroEyebrow(this.label, {super.key});

  final String label;

  /// The dot before the label.
  static const double _dot = 6;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.ms,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: const SizedBox.square(dimension: _dot),
            ),
            const SizedBox(width: AppSpacing.sm),
            // Flexible: a label wider than the card wraps, never overflows.
            Flexible(
              child: Text(
                label.toUpperCase(),
                style: AppTypography.overline.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A form or a list under a hero (the plan and month-end steps, Settings):
/// back or close, the step, the title and [subtitle] on the hero, from the
/// screen's top edge on a phone and as a band on desktop; [children] under it.
class HeroFormList extends StatelessWidget {
  const HeroFormList({
    required this.title,
    required this.children,
    this.eyebrow,
    this.subtitle,
    this.onClose,
    this.onBack,
    this.footer,
    super.key,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final VoidCallback? onClose;

  /// Last in the hero, under the title: Settings' profile.
  final Widget? footer;

  /// Back instead of close, for a screen pushed over another.
  final VoidCallback? onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final desktop = context.screenSize.isDesktop;
    final colors = LoomiaColors.of(context);
    final close = onClose;
    final back = onBack;
    final below = subtitle;
    final footer = this.footer;
    final leading = [
      if (close != null)
        HeroIconButton(
          icon: Icons.close_rounded,
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: close,
        ),
      if (back != null)
        BackButton(onPressed: back, style: HeroIconButton.styleOf(context)),
    ];
    final topBar = Semantics(
      container: true,
      child: LoomiaTopBar(eyebrow: eyebrow, title: title, gap: 0, onHero: true),
    );
    final rest = [
      if (below != null)
        Text(
          below,
          style: AppTypography.bodyLarge.copyWith(color: colors.onHeroQuiet),
        ),
      ?footer,
    ];
    final items = [
      for (final child in children)
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: desktop ? 0 : AppSpacing.md,
          ),
          child: child,
        ),
    ];
    // Phone and tablet share one tree, the hero collapsing on a phone only:
    // a rotation keeps what the form holds (#666).
    if (!desktop) {
      // Scrolled, the hero keeps back or close and the title, in a compact
      // bar; the subtitle and the footer slide away (#656).
      return NotificationListener<Notification>(
        // The bar covers the status bar itself: a StatusBarScrim around
        // the screen would frost the gradient.
        onNotification: context.screenSize.isMobile
            ? StatusBarScrim.hidesScroll
            : (_) => false,
        child: CustomScrollView(
          slivers: [
            CollapsingHero(
              collapses: context.screenSize.isMobile,
              expanded: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.md,
                children: [
                  for (final button in leading)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: button,
                    ),
                  topBar,
                ],
              ),
              collapsed: Row(
                spacing: AppSpacing.sm,
                children: [
                  ...leading,
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.titleLarge.copyWith(
                          color: colors.onHero,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              below: rest.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.md,
                      children: rest,
                    ),
              belowGap: AppSpacing.md,
              body: SliverPadding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.lg,
                  bottom: AppSpacing.md,
                ),
                sliver: SliverList.list(children: items),
              ),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: desktop
          ? const EdgeInsets.all(AppSpacing.md)
          : const EdgeInsets.only(bottom: AppSpacing.md),
      children: [
        HeroPanel(
          shape: desktop ? HeroShape.band : HeroShape.screenTop,
          gap: AppSpacing.md,
          children: [
            for (final button in leading)
              Align(alignment: AlignmentDirectional.centerStart, child: button),
            topBar,
            ...rest,
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        ...items,
      ],
    );
  }
}

/// A hero card's first line: its [HeroEyebrow] and, at the line's end, a
/// short [status] ("2 of 15 done", "On pace"). When both do not fit (a long
/// French label, a large text size), the status drops under the eyebrow,
/// whole: it carries meaning, so it is never cut.
class HeroCardHead extends StatelessWidget {
  const HeroCardHead({required this.eyebrow, this.status, super.key});

  final String eyebrow;
  final Widget? status;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Full width, so spaceBetween puts the status at the line's end.
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [HeroEyebrow(eyebrow), ?status],
    ),
  );
}
