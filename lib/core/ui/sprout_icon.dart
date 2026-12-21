import 'package:material_ui/material_ui.dart';

/// A prospect's sign (Figma Icon/sprout): a stem and two leaves, stroked.
/// Sized and coloured by the [IconTheme], as an [Icon] is; no semantics of
/// its own, the badge or the chip says the stage.
class SproutIcon extends StatelessWidget {
  const SproutIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final color = theme.color!;
    return SizedBox.square(
      dimension: theme.size,
      child: CustomPaint(
        painter: _SproutPainter(
          color.withValues(alpha: color.a * (theme.opacity ?? 1)),
        ),
      ),
    );
  }
}

/// On Figma's 24 grid, scaled to the size: stroke 2 on 24.
class _SproutPainter extends CustomPainter {
  _SproutPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawLine(const Offset(12, 10.5), const Offset(12, 21), paint)
      ..drawPath(_leaf(const Offset(12, 14), const Offset(4.5, 7)), paint)
      ..drawPath(_leaf(const Offset(12, 11), const Offset(19.5, 4)), paint);
  }

  /// A lens from [a] to [b]: two curves bulging either side of the line.
  static Path _leaf(Offset a, Offset b) {
    final mid = (a + b) / 2;
    final along = b - a;
    final bulge = Offset(-along.dy, along.dx) / along.distance * 4.5;
    final left = mid + bulge;
    final right = mid - bulge;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(left.dx, left.dy, b.dx, b.dy)
      ..quadraticBezierTo(right.dx, right.dy, a.dx, a.dy)
      ..close();
  }

  @override
  bool shouldRepaint(_SproutPainter old) => old.color != color;
}
