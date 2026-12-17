import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/hero_panel.dart';
import 'package:loomia/core/ui/status_bar_scrim.dart';
import 'package:material_ui/material_ui.dart';

const _footer = Key('footer');

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 47);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: StatusBarScrim(
          child: HeroFormList(
            title: 'Settings',
            onBack: () {},
            footer: const SizedBox(key: _footer, height: 80),
            children: [
              for (var i = 0; i < 30; i++)
                SizedBox(height: 60, child: Text('Row $i')),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('phone, scrolled: back and the title stay, the footer goes', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(_footer), findsOneWidget);

    // Short of the end, where Android's stretch takes the frost (#668).
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.byKey(_footer), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    final back = tester.getRect(find.byType(BackButton));
    expect(back.top, greaterThanOrEqualTo(47));
    expect(back.bottom, lessThan(150));
    // The hero's own frost only: the status bar's band stays off its
    // gradient.
    expect(
      tester
          .widgetList<BackdropFilter>(find.byType(BackdropFilter))
          .where((filter) => filter.enabled),
      hasLength(1),
    );
  });

  testWidgets('a rotation from a tablet keeps what a field holds (#666)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: HeroFormList(
            title: 'Plan',
            onBack: () {},
            children: const [TextField()],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '2 800');

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    expect(find.text('2 800'), findsOneWidget);
  });
}
