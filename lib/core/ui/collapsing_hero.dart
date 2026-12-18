import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/loomia_progress_bar.dart';
import 'package:material_ui/material_ui.dart';

/// A phone's screen-top hero that shrinks as the list under it scrolls
/// (#648), as the first sliver of a [CustomScrollView].
///
/// At the top: [expanded], then [pinned], then [below]. Scrolled: [expanded]
/// gives way to [collapsed], [below] slides away under [pinned], and the
/// collapsed hero stays on screen with [pinned] in it. Every step follows
/// the scroll position. Without [pinned] (Today), [collapsed] is all that
/// stays. Collapsed, the gradient turns translucent over a blur of the
/// list scrolling under it (#657).
///
/// Heights come from the widgets themselves, measured each layout, so a
/// French label or a large text size changes nothing.
class CollapsingHero extends StatefulWidget {
  const CollapsingHero({
    required this.expanded,
    required this.collapsed,
    required this.body,
    this.pinned,
    this.below,
    this.gap = AppSpacing.md,
    this.belowGap = AppSpacing.sm,
    this.collapses = true,
    super.key,
  });

  /// Off (a tablet): the whole hero scrolls away with [body], as a plain
  /// box. The page keeps the same tree either way, so a rotation keeps the
  /// state of what is in [body] (a report being typed, #664).
  final bool collapses;

  /// The top of the hero at rest: the full title and its actions.
  final Widget expanded;

  /// Its place once scrolled: a compact title bar.
  final Widget collapsed;

  /// The screen's list, as a sliver, under the hero. A list too short to
  /// scroll the hero closed gets room after it, so the hero never stops
  /// halfway (#662).
  final Widget body;

  /// Under either, never scrolled away: the search.
  final Widget? pinned;

  /// Under [pinned], at rest only: the filters.
  final Widget? below;

  /// Above [pinned].
  final double gap;

  /// Above [below].
  final double belowGap;

  @override
  State<CollapsingHero> createState() => _CollapsingHeroState();
}

class _CollapsingHeroState extends State<CollapsingHero> {
  // Written while the prototypes lay out, read by the hero's own layout
  // right after, in the same pass (SliverResizingHeader lays them out first).
  double _expandedHeight = 0;
  double _collapsedHeight = 0;
  double _maxExtent = 0;
  double _minExtent = 0;

  // The live parts move between a phone's resizing header and a tablet's
  // plain panel, kept by these: a rotation keeps their state, a pending
  // photo save its lock (#666).
  final _expandedKey = GlobalKey();
  final _pinnedKey = GlobalKey();
  final _belowKey = GlobalKey();

  // Android stretches an overscroll through a shader filter around the whole
  // list, hero included, and the hero's blur doesn't work inside it: the
  // gradient would show what's under it, sharp (#668). The stretch under a
  // collapsed hero only comes at the list's end, so there the frost goes.
  ScrollPosition? _position;
  final _atEnd = ValueNotifier(false);

  void _onScroll() {
    // Mid-layout (a correction, a drag ending during layout): read it once
    // the frame is done, never rebuild the tree while it is built.
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (mounted && _position != null) _onScroll();
      });
      return;
    }
    final position = _position!;
    _atEnd.value =
        position.hasContentDimensions &&
        position.pixels >= position.maxScrollExtent;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Theme.of(context).platform == TargetPlatform.android
        ? Scrollable.maybeOf(context)?.position
        : null;
    if (position == _position) return;
    _position?.removeListener(_onScroll);
    _position?.isScrollingNotifier.removeListener(_onScroll);
    _position = position?..addListener(_onScroll);
    // A drag starting: the end may have moved without a scroll.
    position?.isScrollingNotifier.addListener(_onScroll);
    _atEnd.value = false;
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    _position?.isScrollingNotifier.removeListener(_onScroll);
    _atEnd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final below = widget.below;
    final pinned = [
      if (widget.pinned case final pinned?) ...[
        SizedBox(height: widget.gap),
        pinned,
      ],
    ];
    final expanded = KeyedSubtree(key: _expandedKey, child: widget.expanded);
    final livePinned = [
      if (widget.pinned case final pinned?) ...[
        SizedBox(height: widget.gap),
        KeyedSubtree(key: _pinnedKey, child: pinned),
      ],
    ];
    final liveBelow = below == null
        ? null
        : KeyedSubtree(key: _belowKey, child: below);
    final padding =
        HeroPanel.defaultPadding.vertical + MediaQuery.paddingOf(context).top;
    final header = SliverResizingHeader(
      maxExtentPrototype: _Prototype(
        onHeight: (height) => _maxExtent = height,
        child: HeroPanel(
          gap: 0,
          children: [
            _Prototype(
              onHeight: (height) => _expandedHeight = height,
              child: widget.expanded,
            ),
            ...pinned,
            if (below != null) ...[SizedBox(height: widget.belowGap), below],
          ],
        ),
      ),
      minExtentPrototype: _Prototype(
        onHeight: (height) => _minExtent = height,
        child: HeroPanel(
          gap: 0,
          children: [
            _Prototype(
              onHeight: (height) => _collapsedHeight = height,
              child: widget.collapsed,
            ),
            ...pinned,
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          final range = _maxExtent - _minExtent;
          // 0 at rest, 1 fully collapsed.
          final t = range <= 0
              ? 0.0
              : ((_maxExtent - height) / range).clamp(0.0, 1.0);
          final top = lerpDouble(_expandedHeight, _collapsedHeight, t)!;
          return SizedBox(
            height: height,
            // Cut to the panel's own shape: what slides under it never shows
            // past its edge, and a card's shadow keeps the panel's padding.
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(AppRadii.hero),
              ),
              // Frosted once fully collapsed only, the gradient eased in: no
              // blur while the hero resizes, either way (off from the first
              // frame of an expand), and a blur whose strength never changes
              // frame by frame with the scroll (#657, laggy that way).
              child: ValueListenableBuilder(
                valueListenable: _atEnd,
                builder: (context, atEnd, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: t == 1 && !atEnd ? 1 : 0),
                  duration: context.motion(AppMotion.quick),
                  builder: (context, frost, _) => HeroPanel(
                    gap: 0,
                    frost: frost,
                    blur: t == 1 && !atEnd,
                    children: [
                      SizedBox(
                        height: math.max(0, height - padding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // One of the two at a time, each faded out by the
                            // middle: the swap there is invisible.
                            SizedBox(
                              height: top,
                              child: Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  // Both stay mounted, the hidden one
                                  // offstage: a pending photo save keeps its
                                  // lock through a collapse (#660).
                                  Positioned(
                                    top: 0,
                                    left: 0,
                                    right: 0,
                                    child: Visibility(
                                      visible: t < .5,
                                      maintainState: true,
                                      child: Opacity(
                                        opacity: math.max(0, 1 - t * 2),
                                        child: expanded,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    left: 0,
                                    right: 0,
                                    child: Visibility(
                                      visible: t >= .5,
                                      maintainState: true,
                                      child: Opacity(
                                        opacity: math.max(0, t * 2 - 1),
                                        child: widget.collapsed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ...livePinned,
                            if (liveBelow != null)
                              // What is left of the hero's height: [below] slides
                              // under the pinned part, cut at the hero's edge
                              // (the clip around the panel). Gone by the middle,
                              // as [expanded]: a tall card never lingers half
                              // seen (#662).
                              Expanded(
                                child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  minHeight: 0,
                                  maxHeight: double.infinity,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      top: widget.belowGap,
                                    ),
                                    child: Visibility(
                                      visible: t < .5,
                                      maintainState: true,
                                      child: Opacity(
                                        opacity: math.max(0, 1 - t * 2),
                                        child: liveBelow,
                                      ),
                                    ),
                                  ),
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
          );
        },
      ),
    );
    return SliverMainAxisGroup(
      slivers: [
        if (widget.collapses)
          header
        else
          SliverToBoxAdapter(
            child: HeroPanel(
              gap: 0,
              children: [
                expanded,
                ...livePinned,
                if (liveBelow != null) ...[
                  SizedBox(height: widget.belowGap),
                  liveBelow,
                ],
              ],
            ),
          ),
        widget.body,
        // Room for the rest of the collapse, read after the header has
        // measured itself in this same layout.
        SliverLayoutBuilder(
          builder: (context, constraints) {
            // The body changed size (a search narrowing the list): the
            // offset may now sit at the new end with no scroll to say so,
            // only a correction during layout (#668).
            if (_position != null) _onScroll();
            return SliverToBoxAdapter(
              child: SizedBox(
                height: !widget.collapses
                    ? 0
                    : math.max(
                        0,
                        constraints.viewportMainAxisExtent +
                            (_maxExtent - _minExtent) -
                            constraints.precedingScrollExtent,
                      ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// A [CollapsingHero.collapsed] for a tab's hero (Today, Goals): the title
/// over a quiet line, the account at the end, and the screen's [progress]
/// under them, kept on screen as a slim bar (#649).
class CollapsedHeroBar extends StatelessWidget {
  const CollapsedHeroBar({
    required this.title,
    required this.subtitle,
    this.progress,
    this.account,
    super.key,
  });

  final String title;
  final String subtitle;

  /// From 0 to 1, with its label.
  final ({double value, String label})? progress;
  final Widget? account;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final account = this.account;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        color: colors.onHero,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.onHeroQuiet,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ?account,
          ],
        ),
        if (progress case (:final value, :final label)) ...[
          const SizedBox(height: AppSpacing.md),
          LoomiaProgressBar(
            tone: ProgressTone.onHero,
            value: value,
            leadingLabel: label,
          ),
        ],
      ],
    );
  }
}

/// A copy laid out for its height only: never painted, tapped or read out,
/// and skipped by test finders, which see the hero itself once.
class _Prototype extends SingleChildRenderObjectWidget {
  const _Prototype({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  SingleChildRenderObjectElement createElement() => _PrototypeElement(this);

  @override
  _RenderPrototype createRenderObject(BuildContext context) =>
      _RenderPrototype(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderPrototype renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _PrototypeElement extends SingleChildRenderObjectElement {
  _PrototypeElement(_Prototype super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {}
}

class _RenderPrototype extends RenderProxyBox {
  _RenderPrototype(this.onHeight);

  ValueChanged<double> onHeight;

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}
}
