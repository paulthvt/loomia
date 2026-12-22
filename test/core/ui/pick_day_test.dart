import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/core/ui/pick_day.dart';
import 'package:material_ui/material_ui.dart';

/// Opens pickYear from a button; [results] gets what it returned.
Future<List<int?>> _open(WidgetTester tester) async {
  final results = <int?>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async => results.add(
                await pickYear(context, initial: 1996, first: 1900, last: 2026),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return results;
}

void main() {
  testWidgets('pickYear: a year from the grid closes it', (tester) async {
    final results = await _open(tester);

    expect(find.byType(YearPicker), findsOneWidget);
    expect(find.text('Select year'), findsOneWidget);
    await tester.tap(find.text('1997'));
    await tester.pumpAndSettle();

    expect(find.byType(YearPicker), findsNothing);
    expect(results, [1997]);
  });

  testWidgets('pickYear: Cancel returns null', (tester) async {
    final results = await _open(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(results, [null]);
  });

  testWidgets('pickYear: the same grid on iOS', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final results = await _open(tester);

      await tester.tap(find.text('1997'));
      await tester.pumpAndSettle();

      expect(results, [1997]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
