import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/core/ui/sprout_icon.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('sized by the IconTheme, 24 by default', (tester) async {
    await tester.pumpWidget(const Center(child: SproutIcon()));
    expect(tester.getSize(find.byType(SproutIcon)), const Size.square(24));

    await tester.pumpWidget(
      const Center(
        child: IconTheme(data: IconThemeData(size: 18), child: SproutIcon()),
      ),
    );
    expect(tester.getSize(find.byType(SproutIcon)), const Size.square(18));
  });
}
