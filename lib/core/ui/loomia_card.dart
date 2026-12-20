import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The Horizon card (`AppTheme.card`): the soft shadow on a box behind a
/// Material that paints the fill, so rows' ink and selected fills show on
/// the card, clipped to its corners.
class LoomiaCard extends StatefulWidget {
  const LoomiaCard({
    required this.child,
    this.onTap,
    this.outlined = false,
    this.semanticContainer = true,
    this.square = false,
    this.color,
    super.key,
  });

  final Widget child;

  /// Edge to edge, as a phone's calendar grid (#624): no rounded corners.
  final bool square;

  /// The fill instead of the card's own: a contact's date is in accent
  /// (#670).
  final Color? color;

  /// The whole card as one tap target.
  final VoidCallback? onTap;

  /// A hairline with no fill or shadow, for what is over (#451).
  final bool outlined;

  /// As `Card.semanticContainer`: one node for the card, or false so each
  /// child reads on its own.
  final bool semanticContainer;

  @override
  State<LoomiaCard> createState() => _LoomiaCardState();
}

class _LoomiaCardState extends State<LoomiaCard> {
  /// Under the pointer: the card keeps its fill and gains a hairline. A wash
  /// would be the canvas's own tone and lose the card (#572).
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final card = AppTheme.card(context);
    final outlined = widget.outlined;
    final radius = widget.square
        ? BorderRadius.zero
        : BorderRadius.circular(AppRadii.card);
    final shape = RoundedRectangleBorder(
      borderRadius: radius,
      side: _hovered
          ? BorderSide(color: colors.borderStrong)
          : outlined
          ? BorderSide(color: colors.borderSubtle)
          : BorderSide.none,
    );
    final tap = widget.onTap;
    final material = Material(
      color: outlined ? Colors.transparent : widget.color ?? card.color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        explicitChildNodes: !widget.semanticContainer,
        child: tap == null
            ? widget.child
            : InkWell(
                onTap: tap,
                onHover: (hovered) => setState(() => _hovered = hovered),
                hoverColor: Colors.transparent,
                customBorder: shape,
                child: widget.child,
              ),
      ),
    );
    return Semantics(
      container: widget.semanticContainer,
      child: outlined
          ? material
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: card.boxShadow,
              ),
              child: material,
            ),
    );
  }
}
