import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/collapsing_hero.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:material_ui/material_ui.dart';

const _pinned = Key('pinned');

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            const CollapsingHero(
              expanded: SizedBox(height: 120, child: Text('Big title')),
              collapsed: SizedBox(height: 40, child: Text('Small title')),
              pinned: SizedBox(key: _pinned, height: 48, child: TextField()),
              below: SizedBox(height: 90, child: Text('Filters')),
            ),
            SliverList.list(
              children: [
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('Row $i')),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  // Padding (md + lg) around expanded + md + pinned + sm + below.
  const expanded = 16 + 24 + 120 + 16 + 48 + 8 + 90;
  const collapsed = 16 + 24 + 40 + 16 + 48;

  testWidgets('at rest: the whole hero, each part found once', (tester) async {
    await _pump(tester);

    expect(tester.getSize(find.byType(HeroPanel)).height, expanded);
    // The measuring copies are not there for finders.
    expect(find.text('Big title'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Small title'), findsNothing);
    expect(find.byKey(_pinned), findsOneWidget);
  });

  testWidgets('scrolled: the compact title and the pinned part stay', (
    tester,
  ) async {
    await _pump(tester);

    // Halfway: shorter, still the expanded title, faded.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final half = tester.getSize(find.byType(HeroPanel)).height;
    expect(half, lessThan(expanded));
    expect(half, greaterThan(collapsed));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HeroPanel)).height, collapsed);
    expect(tester.getTopLeft(find.byType(HeroPanel)).dy, 0);
    expect(find.text('Small title'), findsOneWidget);
    expect(find.text('Big title'), findsNothing);
    expect(find.text('Filters'), findsNothing);
    expect(
      tester.getBottomLeft(find.byKey(_pinned)).dy,
      collapsed - 24, // The panel's bottom padding.
    );

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HeroPanel)).height, expanded);
    expect(find.text('Big title'), findsOneWidget);
  });

  testWidgets('blurs the list under it once collapsed, not while resizing', (
    tester,
  ) async {
    await _pump(tester);
    expect(_blurs(tester), isFalse);

    // Still resizing: no blur yet.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(_blurs(tester), isFalse);

    // Just collapsed (range: expanded - collapsed), then back.
    await tester.drag(
      find.byType(CustomScrollView),
      Offset(0, -(expanded - collapsed + 20).toDouble()),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HeroPanel)).height, collapsed);
    expect(_blurs(tester), isTrue);

    // Expanding again, finger still down: off from the first frame, not
    // once the frost has faded.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(CustomScrollView)),
    );
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 20));
    }
    await tester.pump();
    expect(
      tester.getSize(find.byType(HeroPanel)).height,
      greaterThan(collapsed),
    );
    expect(_blurs(tester), isFalse);
    await gesture.up();
  });

  testWidgets('the pinned search keeps its focus as the frost comes in', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(_focused(tester), isTrue);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(_blurs(tester), isTrue);
    expect(_focused(tester), isTrue);
  });
}

bool _blurs(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .any((filter) => filter.enabled);

bool _focused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
