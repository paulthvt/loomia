import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';
import 'package:loomia/features/sharing/presentation/share_switches.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

Future<List<(ShareItem, bool)>> _pump(
  WidgetTester tester, {
  required Set<ShareItem> items,
  String name = 'Marie',
}) async {
  final changes = <(ShareItem, bool)>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ShareSwitches(
            items: items,
            name: name,
            onChanged: (item, on) => changes.add((item, on)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

SwitchListTile _switch(WidgetTester tester, String title) =>
    tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title));

void main() {
  const goals = 'Your volumes and level for the month';
  const targets = 'Your targets for prospects, customers, team and loyalty';

  testWidgets('five switches in order', (tester) async {
    await _pump(tester, items: acceptDefaults);

    final titles = [
      goals,
      targets,
      'How your month is going',
      'Your why and your own goal',
      'Get tasks from Marie',
    ];
    final tops = [
      for (final title in titles)
        tester.getTopLeft(find.widgetWithText(SwitchListTile, title)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(_switch(tester, goals).value, isTrue);
    expect(_switch(tester, 'Get tasks from Marie').value, isTrue);
    expect(_switch(tester, 'How your month is going').value, isFalse);
  });

  testWidgets('sub-switches follow goals', (tester) async {
    final changes = await _pump(tester, items: {ShareItem.activityTargets});

    expect(_switch(tester, targets).value, isTrue);
    expect(_switch(tester, targets).onChanged, isNull);
    expect(_switch(tester, 'How your month is going').onChanged, isNull);
    expect(_switch(tester, 'Your why and your own goal').onChanged, isNotNull);

    await tester.tap(find.widgetWithText(SwitchListTile, goals));
    expect(changes, [(ShareItem.goals, true)]);
  });

  testWidgets('no name', (tester) async {
    await _pump(tester, items: const {}, name: '');

    expect(find.text('Get tasks they send you'), findsOneWidget);
  });
}
