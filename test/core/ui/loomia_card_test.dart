import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/loomia_card.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hovered, the card keeps its fill and gains a hairline (#572)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: LoomiaCard(
              onTap: () {},
              child: const SizedBox(width: 200, height: 80),
            ),
          ),
        ),
      ),
    );
    Material card() => tester.widget<Material>(
      find.descendant(
        of: find.byType(LoomiaCard),
        matching: find.byType(Material),
      ),
    );
    BorderSide side() => (card().shape! as RoundedRectangleBorder).side;
    expect(side(), BorderSide.none);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(LoomiaCard)));
    await tester.pump();

    expect(side().color, LoomiaColors.light.borderStrong);
    expect(card().color, LoomiaColors.light.surfaceDefault);
    final ink = tester.widget<InkWell>(find.byType(InkWell));
    expect(ink.hoverColor, Colors.transparent);
  });
}
