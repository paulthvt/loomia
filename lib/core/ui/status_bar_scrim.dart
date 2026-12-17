import 'dart:ui' show ImageFilter;

import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/layout/breakpoints.dart';
import 'package:material_ui/material_ui.dart';

/// The status bar's band, frosted: the screen's background colour over a blur, over a list
/// whose hero paints under the status bar: hidden at the top, so the hero
/// shows through, faded in once the list scrolls, so the content no longer
/// mixes with the clock and icons. No height, so nothing, where the screen
/// keeps clear of the status bar (desktop's SafeArea).
class StatusBarScrim extends StatefulWidget {
  const StatusBarScrim({required this.child, super.key});

  /// Holds the list; only its outermost vertical scrollable counts.
  final Widget child;

  /// For a [NotificationListener] around a list whose hero covers the status
  /// bar itself (a phone's collapsing hero): stops every scroll away from the
  /// top, so a scrim around the screen never frosts the gradient. "At the
  /// top" still goes through: a scrim left on by the list it replaces (a
  /// tablet's, before a rotation) turns off with the new list's first layout.
  static bool hidesScroll(Notification notification) => switch (notification) {
    ScrollNotification(:final metrics) ||
    ScrollMetricsNotification(
      :final metrics,
    ) => metrics.pixels > metrics.minScrollExtent,
    _ => false,
  };

  @override
  State<StatusBarScrim> createState() => _StatusBarScrimState();
}

class _StatusBarScrimState extends State<StatusBarScrim> {
  var _scrolled = false;
  ScreenSize? _size;

  // A rotation keeps the list, so no first layout at its top turns the band
  // off: a tablet's frost would stay over a phone's hero, whose listener
  // lets no later scroll through.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = context.screenSize;
    if (_size != null && size != _size) _scrolled = false;
    _size = size;
  }

  // Scrolls, and a new list's first layout: a step that replaces a scrolled
  // one starts at its top and sends no scroll.
  bool _onNotification(Notification notification) {
    final (depth, metrics) = switch (notification) {
      ScrollNotification(:final depth, :final metrics) ||
      ScrollMetricsNotification(
        :final depth,
        :final metrics,
      ) => (depth, metrics),
      _ => (-1, null),
    };
    if (depth == 0 && metrics != null && metrics.axis == Axis.vertical) {
      final scrolled = metrics.pixels > metrics.minScrollExtent;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener(
          onNotification: _onNotification,
          child: widget.child,
        ),
        PositionedDirectional(
          top: 0,
          start: 0,
          end: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(
            // The blur's strength eases rather than an Opacity over it:
            // an Opacity doesn't fade a BackdropFilter's blur everywhere.
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: _scrolled ? 1 : 0),
              duration: context.motion(AppMotion.quick),
              builder: (context, t, _) => t == 0
                  // Hidden: no filter at all, nothing for the GPU.
                  ? const SizedBox.shrink()
                  : ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(
                          sigmaX: AppElevation.frostBlur * t,
                          sigmaY: AppElevation.frostBlur * t,
                        ),
                        child: ColoredBox(
                          color: surface.withValues(
                            alpha: AppElevation.frostOpacity * t,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
