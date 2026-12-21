import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:material_ui/material_ui.dart';

Widget _ring({
  required bool selected,
  bool reduce = false,
  bool draws = true,
  VoidCallback? tap,
}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: TickRing(
        selected: selected,
        onPressed: tap,
        tooltip: 'Done',
        draws: draws,
      ),
    ),
  ),
);

CheckPainter? _painter(WidgetTester tester) {
  final paints = tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byType(TickRing),
      matching: find.byType(CustomPaint),
    ),
  );
  for (final paint in paints) {
    if (paint.painter case final CheckPainter check) return check;
  }
  return null;
}

void main() {
  testWidgets('empty: the faint check icon, no drawing', (tester) async {
    await tester.pumpWidget(_ring(selected: false));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(_painter(tester), isNull);
  });

  testWidgets('selected: the check is drawn over 240ms', (tester) async {
    await tester.pumpWidget(_ring(selected: false));
    await tester.pumpWidget(_ring(selected: true));
    await tester.pump(AppMotion.medium ~/ 2);
    expect(_painter(tester)!.progress, inExclusiveRange(0, 1));
    await tester.pump(AppMotion.medium ~/ 2 + const Duration(milliseconds: 1));
    // Whole: the glyph again, as the design draws it.
    expect(_painter(tester), isNull);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).isSelected,
      isTrue,
    );
  });

  testWidgets('no longer selected: it un-draws in 120ms', (tester) async {
    await tester.pumpWidget(_ring(selected: false));
    await tester.pumpWidget(_ring(selected: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_ring(selected: false));
    await tester.pump(AppMotion.fast ~/ 2);
    expect(_painter(tester)!.progress, inExclusiveRange(0, 1));
    await tester.pump(AppMotion.fast ~/ 2);
    expect(_painter(tester), isNull);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('built selected: the ticked glyph at once', (tester) async {
    await tester.pumpWidget(_ring(selected: true));
    expect(_painter(tester), isNull);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('reduce motion: the whole check fades in over 120ms', (
    tester,
  ) async {
    await tester.pumpWidget(_ring(selected: false, reduce: true));
    await tester.pumpWidget(_ring(selected: true, reduce: true));
    await tester.pump(AppMotion.fast ~/ 2);
    expect(_painter(tester)!.progress, 1);
    final fade = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(TickRing),
        matching: find.byType(Opacity),
      ),
    );
    expect(fade.opacity, inExclusiveRange(0, 1));
    await tester.pump(AppMotion.fast ~/ 2);
    expect(_painter(tester), isNull);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('draws: false calls back and never draws', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _ring(selected: false, draws: false, tap: () => taps++),
    );
    await tester.tap(find.byTooltip('Done'));
    await tester.pump(AppMotion.medium ~/ 2);
    expect(taps, 1);
    expect(_painter(tester), isNull);
    await tester.pumpAndSettle();
    expect(_painter(tester), isNull);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).isSelected,
      isNull,
    );
  });

  testWidgets('draws: false is a plain button, not a toggle', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_ring(selected: false, draws: false, tap: () {}));
    final data = tester
        .getSemantics(find.byType(IconButton))
        .getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isSelected, Tristate.none);
    expect(data.flagsCollection.isToggled, Tristate.none);
    expect(data.tooltip, 'Done');
    semantics.dispose();
  });

  testWidgets('keeps the ring button: tooltip and tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_ring(selected: false, tap: () => taps++));
    await tester.tap(find.byTooltip('Done'));
    expect(taps, 1);
    expect(tester.getSize(find.byType(IconButton)).width, 48);
  });
}
