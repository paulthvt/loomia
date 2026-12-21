import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/loomia_avatar.dart';
import 'package:loomia/core/ui/preview_photo.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    ),
  );
  // Image decoding is real async work, outside the fake clock.
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage(
        (element.widget as Image).image,
        element,
        onError: (_, _) {},
      );
    }
  });
  await tester.pumpAndSettle();
}

Finder _shownImage() => find.byWidgetPredicate(
  (widget) => widget is RawImage && widget.image != null,
);

void main() {
  testWidgets('without a photo: initials', (tester) async {
    await _pump(tester, const LoomiaAvatar(name: 'Marie Dupont'));

    expect(find.text('MD'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Marie Dupont')), findsOneWidget);
  });

  testWidgets('with a photo: the photo over the initials', (tester) async {
    await _pump(
      tester,
      LoomiaAvatar(name: 'Marie Dupont', photo: MemoryImage(previewPhoto)),
    );

    expect(_shownImage(), findsOneWidget);
    expect(find.text('MD'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Marie Dupont')), findsOneWidget);
  });

  testWidgets('a photo that fails to load: initials, no error', (tester) async {
    await _pump(
      tester,
      LoomiaAvatar(
        name: 'Marie Dupont',
        photo: MemoryImage(Uint8List.fromList([0, 1, 2, 3])),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(_shownImage(), findsNothing);
    expect(find.text('MD'), findsOneWidget);
  });

  testWidgets('PhotoAvatar without a path needs no ProviderScope', (
    tester,
  ) async {
    await _pump(tester, const PhotoAvatar(name: 'Marie Dupont'));

    expect(tester.takeException(), isNull);
    expect(find.text('MD'), findsOneWidget);
  });

  testWidgets('dark: the initials disc stands out from the card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: LoomiaAvatar(name: 'Marie Dupont')),
      ),
    );

    final disc = tester.widget<Container>(
      find.ancestor(of: find.text('MD'), matching: find.byType(Container)),
    );
    final fill = (disc.decoration! as BoxDecoration).color!;
    final card = LoomiaColors.dark.surfaceDefault;
    // primaryContainer (#271E16) is 1.06:1 on the card; the mockup's 1.17.
    expect(
      (fill.computeLuminance() + 0.05) / (card.computeLuminance() + 0.05),
      greaterThan(1.15),
    );
  });

  testWidgets('light: the initials disc keeps primaryContainer', (
    tester,
  ) async {
    await _pump(tester, const LoomiaAvatar(name: 'Marie Dupont'));

    final disc = tester.widget<Container>(
      find.ancestor(of: find.text('MD'), matching: find.byType(Container)),
    );
    expect(
      (disc.decoration! as BoxDecoration).color,
      AppTheme.light.colorScheme.primaryContainer,
    );
  });

  group('badge', () {
    const badge = (icon: Icon(Icons.shopping_bag_outlined), label: 'Customer');

    testWidgets('shows its icon at the bottom right', (tester) async {
      await _pump(
        tester,
        const LoomiaAvatar(name: 'Marie Dupont', badge: badge),
      );

      final icon = find.byIcon(Icons.shopping_bag_outlined);
      expect(icon, findsOneWidget);
      final centre = tester.getCenter(find.text('MD'));
      expect(tester.getCenter(icon).dx, greaterThan(centre.dx));
      expect(tester.getCenter(icon).dy, greaterThan(centre.dy));
    });

    testWidgets('a drawn glyph takes the badge size, from its IconTheme', (
      tester,
    ) async {
      await _pump(
        tester,
        const LoomiaAvatar(
          name: 'Marie Dupont',
          badge: (icon: SproutIcon(), label: 'Prospect'),
        ),
      );

      expect(
        tester.getSize(find.byType(SproutIcon)),
        Size.square(AvatarSize.row.badge * 2 / 3),
      );
    });

    testWidgets('semantics read name and stage', (tester) async {
      await _pump(
        tester,
        const LoomiaAvatar(name: 'Marie Dupont', badge: badge),
      );

      expect(find.bySemanticsLabel('Marie Dupont, Customer'), findsOneWidget);
      expect(find.bySemanticsLabel('Marie Dupont'), findsNothing);
    });

    testWidgets('no badge, no icon', (tester) async {
      await _pump(tester, const LoomiaAvatar(name: 'Marie Dupont'));

      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('long press shows the label', (tester) async {
      await _pump(
        tester,
        const LoomiaAvatar(name: 'Marie Dupont', badge: badge),
      );

      await tester.longPress(find.byIcon(Icons.shopping_bag_outlined));
      await tester.pump();
      expect(find.text('Customer'), findsOneWidget);
    });
  });
}
