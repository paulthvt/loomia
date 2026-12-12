import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:material_ui/material_ui.dart';

final _frost = find.descendant(
  of: find.byType(StatusBarScrim),
  matching: find.byType(BackdropFilter),
);

Widget _app(Key list) => MaterialApp(
  theme: AppTheme.light,
  home: MediaQuery(
    data: const MediaQueryData(padding: EdgeInsets.only(top: 40)),
    child: Scaffold(
      body: StatusBarScrim(
        child: ListView(
          key: list,
          children: [
            for (var i = 0; i < 30; i++)
              SizedBox(height: 80, child: Text('row $i')),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('frosts once the list scrolls, clears back at the top', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 40)),
          child: Scaffold(
            body: StatusBarScrim(
              child: ListView(
                children: [
                  for (var i = 0; i < 30; i++)
                    SizedBox(height: 80, child: Text('row $i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(_frost, findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(_frost, findsOneWidget);
    expect(tester.getSize(_frost).height, 40);

    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(_frost, findsNothing);
  });

  // The close flow swaps a scrolled step for the next one, at its top.
  testWidgets('clears when a new list replaces a scrolled one', (tester) async {
    await tester.pumpWidget(_app(const ValueKey('step 1')));
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(_frost, findsOneWidget);

    await tester.pumpWidget(_app(const ValueKey('step 2')));
    await tester.pumpAndSettle();
    expect(_frost, findsNothing);
  });
}
