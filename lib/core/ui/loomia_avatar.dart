import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_typography.dart';
import 'package:loomia/core/photos/photo_repository.dart';
import 'package:material_ui/material_ui.dart';

/// The sizes the product uses (`docs/design/components.md` #4): inline in a
/// sentence, dense list or stack, list row, contact header, the contact's
/// identity hero.
enum AvatarSize {
  inline(24),
  dense(32),
  row(40),
  header(56),
  hero(76);

  const AvatarSize(this.diameter);

  final double diameter;

  /// The stage badge's circle at this size: 18 px on the 40 px row avatar.
  double get badge => diameter * 0.45;

  TextStyle get _style => switch (this) {
    AvatarSize.inline => AppTypography.overline,
    AvatarSize.dense => AppTypography.caption,
    AvatarSize.row => AppTypography.label,
    AvatarSize.header => AppTypography.title,
    AvatarSize.hero => AppTypography.headline,
  };
}

/// A small sign on an avatar's bottom right — a stage — and the word it
/// stands for, read with the name and shown on long press or hover.
/// [icon] is sized and coloured through an [IconTheme]: an [Icon], or a
/// drawn glyph such as `SproutIcon`.
typedef AvatarBadge = ({Widget icon, String label});

/// A person. Circular at every size, initials never a generic glyph
/// (design principle #2). A [photo] covers the initials once it loads; while
/// it loads and if it fails, the initials show.
class LoomiaAvatar extends StatelessWidget {
  const LoomiaAvatar({
    required this.name,
    this.size = AvatarSize.row,
    this.photo,
    this.badge,
    super.key,
  });

  final String name;
  final AvatarSize size;
  final ImageProvider? photo;
  final AvatarBadge? badge;

  /// First letters of the first and last word — "Marie Dupont" → "MD".
  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return '?';
    final letters = words.length == 1
        ? words.first.substring(0, 1)
        : '${words.first[0]}${words.last[0]}';
    return letters.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = LoomiaColors.of(context);
    final diameter = size.diameter;
    final initials = Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors.avatar, shape: BoxShape.circle),
      child: Text(
        initialsOf(name),
        style: size._style.copyWith(
          color: scheme.onPrimaryContainer,
          letterSpacing: diameter * 0.02,
        ),
      ),
    );
    final image = photo;
    final face = image == null
        ? initials
        : Stack(
            children: [
              initials,
              ClipOval(
                child: Image(
                  image: image,
                  width: diameter,
                  height: diameter,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  // Nothing over the initials until a frame is ready.
                  frameBuilder: (_, child, frame, sync) =>
                      frame == null && !sync ? const SizedBox.shrink() : child,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ],
          );
    final badge = this.badge;
    if (badge == null) return Semantics(label: name, child: face);
    final circle = size.badge;
    return Semantics(
      label: '$name, ${badge.label}',
      // The label says it all; the initials would only repeat the name.
      excludeSemantics: true,
      child: Stack(
        // The badge sits on the edge, as the camera badge does.
        clipBehavior: Clip.none,
        children: [
          face,
          Positioned(
            right: -AppSpacing.xs / 2,
            bottom: -AppSpacing.xs / 2,
            // Default trigger: long press on touch, hover with a mouse; a
            // tap goes through to the row.
            child: Tooltip(
              message: badge.label,
              excludeFromSemantics: true,
              child: Container(
                width: circle,
                height: circle,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceSunken,
                  shape: BoxShape.circle,
                  // In the card's colour, apart from the avatar.
                  border: Border.all(color: colors.surfaceDefault, width: 2),
                ),
                child: IconTheme(
                  data: IconThemeData(
                    size: circle * 2 / 3,
                    color: colors.textMuted,
                  ),
                  child: badge.icon,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [LoomiaAvatar] for a Storage path: the photo once its URL is signed.
/// Without a path it is a plain avatar, needing no `ProviderScope`.
class PhotoAvatar extends StatelessWidget {
  const PhotoAvatar({
    required this.name,
    this.photoPath,
    this.size = AvatarSize.row,
    this.badge,
    super.key,
  });

  final String name;
  final String? photoPath;
  final AvatarSize size;
  final AvatarBadge? badge;

  @override
  Widget build(BuildContext context) {
    final path = photoPath;
    if (path == null) return LoomiaAvatar(name: name, size: size, badge: badge);
    return Consumer(
      builder: (context, ref, _) => LoomiaAvatar(
        name: name,
        size: size,
        photo: ref.watch(photoProvider(path)),
        badge: badge,
      ),
    );
  }
}

/// A group of people as one object — team contexts only, never a row about one
/// person (#5).
class LoomiaAvatarGroup extends StatelessWidget {
  const LoomiaAvatarGroup({required this.names, this.max = 3, super.key});

  final List<String> names;
  final int max;

  @override
  Widget build(BuildContext context) {
    final colors = LoomiaColors.of(context);
    final shown = names.take(max).toList();
    final overflow = names.length - shown.length;
    const overlap = 10.0;
    const ring = 2.0;
    final ringed = AvatarSize.dense.diameter + 2 * ring;

    return Semantics(
      label: '${names.length} people',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, name) in shown.indexed)
            // Container rejects a negative margin; a narrower Align lets the
            // avatar spill left, under nothing, over the one before it.
            Align(
              alignment: Alignment.centerRight,
              widthFactor: index == 0 ? 1 : (ringed - overlap) / ringed,
              child: Container(
                padding: const EdgeInsets.all(ring),
                decoration: BoxDecoration(
                  color: colors.surfaceDefault,
                  shape: BoxShape.circle,
                ),
                child: ExcludeSemantics(
                  child: LoomiaAvatar(name: name, size: AvatarSize.dense),
                ),
              ),
            ),
          if (overflow > 0)
            Container(
              margin: const EdgeInsets.only(left: AppSpacing.xs),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceSunken,
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              child: Text(
                '+$overflow',
                style: AppTypography.caption.copyWith(color: colors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}
