import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/collapsing_hero.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:material_ui/material_ui.dart';

const _pinned = Key('pinned');

var _mounts = 0;

/// The expanded title, counting how often it is built from scratch.
class _Mounted extends StatefulWidget {
  const _Mounted();

  @override
  State<_Mounted> createState() => _MountedState();
}

class _MountedState extends State<_Mounted> {
  @override
  void initState() {
    super.initState();
    _mounts++;
  }

  @override
  Widget build(BuildContext context) => const Text('Big title');
}

Future<void> _pump(
  WidgetTester tester, {
  int rows = 40,
  bool collapses = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            CollapsingHero(
              collapses: collapses,
              expanded: const SizedBox(height: 120, child: _Mounted()),
              collapsed: const SizedBox(height: 40, child: Text('Small title')),
              pinned: const SizedBox(
                key: _pinned,
                height: 48,
                child: TextField(),
              ),
              below: const SizedBox(height: 90, child: Text('Filters')),
              body: SliverList.list(
                children: [
                  for (var i = 0; i < rows; i++)
                    SizedBox(height: 60, child: Text('Row $i')),
                ],
              ),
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

  testWidgets('a part keeps its state through a collapse (#660)', (
    tester,
  ) async {
    await _pump(tester);
    // The measuring copy has one of its own.
    final atRest = _mounts;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(find.text('Big title'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(find.text('Big title'), findsOneWidget);
    // Its pending work (a photo save's lock) is still there.
    expect(_mounts, atRest);
  });

  testWidgets(
    "Android: no frost at the list's end, where it stretches (#668)",
    (tester) async {
      await _pump(tester);
      final list = find.byType(CustomScrollView);
      await tester.drag(list, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(_blurs(tester), isTrue);

      await tester.fling(list, const Offset(0, -20000), 5000);
      await tester.pumpAndSettle();
      expect(_blurs(tester), isFalse);

      await tester.drag(list, const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(_blurs(tester), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Android: a body shrunk to the offset takes the frost too (#668)',
    (tester) async {
      await _pump(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(_blurs(tester), isTrue);

      // Fewer rows, no drag: the offset is corrected to the new end.
      await _pump(tester, rows: 12);
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.pixels, position.maxScrollExtent);
      expect(tester.getSize(find.byType(HeroPanel)).height, collapsed);
      expect(_blurs(tester), isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets("iOS: the frost stays at the list's end", (tester) async {
    await _pump(tester);
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, -20000),
      5000,
    );
    await tester.pumpAndSettle();
    expect(_blurs(tester), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a part keeps its state when the hero stops collapsing (#666)', (
    tester,
  ) async {
    await _pump(tester, collapses: false);
    final mounts = _mounts;
    await _pump(tester);
    await _pump(tester, collapses: false);
    // The measuring copies are the phone's own; the live part moved.
    expect(_mounts, mounts + 1);
  });

  testWidgets('a list too short to scroll it closed still collapses it', (
    tester,
  ) async {
    await _pump(tester, rows: 2);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HeroPanel)).height, collapsed);
    expect(find.text('Small title'), findsOneWidget);
    expect(find.text('Row 1'), findsOneWidget);
  });
}

bool _blurs(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .any((filter) => filter.enabled);

bool _focused(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
