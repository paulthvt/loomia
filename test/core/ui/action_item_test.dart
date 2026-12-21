import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_spacing.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/action_item.dart';
import 'package:loomia/core/ui/tick_ring.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child, {double width = 390}) {
  return tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

final _more = find.byTooltip(RegExp('^More for '));
final _long = 'Back from her holiday today, ' * 6;
final _ring = find.byType(TickRing);

void main() {
  testWidgets('ring and menu sit top right, menu left of ring', (tester) async {
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: 'Back from her holiday today',
        onResolve: () {},
        menu: [(label: 'Later', onTap: () {})],
      ),
    );

    final menu = tester.getRect(_more);
    final ring = tester.getRect(_ring);
    final title = tester.getRect(find.text('Marie Dupont'));
    expect(menu.right, lessThanOrEqualTo(ring.left));
    expect((menu.top - title.top).abs(), lessThanOrEqualTo(AppSpacing.sm));
    expect((ring.top - title.top).abs(), lessThanOrEqualTo(AppSpacing.sm));
    expect(menu.width, greaterThanOrEqualTo(44));
    expect(ring.width, greaterThanOrEqualTo(44));
  });

  testWidgets('the ⋯ names its card: the title, else the name', (tester) async {
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: 'Back from her holiday today',
        menu: [(label: 'Later', onTap: () {})],
      ),
    );
    expect(find.byTooltip('More for Marie Dupont'), findsOneWidget);

    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        title: 'Book the call',
        reason: 'Back from her holiday today',
        menu: [(label: 'Later', onTap: () {})],
      ),
    );
    expect(find.byTooltip('More for Book the call'), findsOneWidget);
  });

  testWidgets('menu entry fires its callback', (tester) async {
    var later = 0;
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: 'Back from her holiday today',
        menu: [(label: 'Later', onTap: () => later++)],
      ),
    );

    await tester.tap(_more);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(later, 1);
    expect(find.text('Later'), findsNothing);
  });

  testWidgets('disabled entry does nothing', (tester) async {
    await _pump(
      tester,
      const ActionItem(
        name: 'Marie Dupont',
        reason: 'Back from her holiday today',
        menu: [(label: 'Later', onTap: null)],
      ),
    );

    await tester.tap(_more);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PopupMenuItem<VoidCallback?>>(
            find.byType(PopupMenuItem<VoidCallback?>),
          )
          .enabled,
      isFalse,
    );
    // Nothing to call: a disabled Material entry takes no tap.
    await tester.tap(find.text('Later'), warnIfMissed: false);
    await tester.pumpAndSettle();
    // A tap outside closes the menu, as any Material menu.
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsNothing);
  });

  testWidgets('no menu, no ⋯', (tester) async {
    await _pump(
      tester,
      ActionItem(name: 'Marie Dupont', reason: 'Say hi', onResolve: () {}),
    );
    expect(_more, findsNothing);
  });

  testWidgets("menu without ring keeps the ring's slot", (tester) async {
    await _pump(
      tester,
      Column(
        children: [
          ActionItem(
            name: 'Marie Dupont',
            reason: 'Say hi',
            onResolve: () {},
            menu: [(label: 'Later', onTap: () {})],
          ),
          ActionItem(
            name: 'Paul Martin',
            reason: 'What comes next',
            menu: [(label: 'Later', onTap: () {})],
          ),
        ],
      ),
    );

    final buttons = _more.evaluate().toList();
    expect(buttons, hasLength(2));
    expect(
      tester.getTopLeft(find.byWidget(buttons[0].widget)).dx,
      tester.getTopLeft(find.byWidget(buttons[1].widget)).dx,
    );
  });

  testWidgets('helpers under the text, natural width', (tester) async {
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: 'Back from her holiday today',
        onResolve: () {},
        helpers: [
          FilledButton.tonal(onPressed: () {}, child: const Text('Message')),
        ],
      ),
    );

    final button = tester.getRect(find.byType(FilledButton));
    final reason = tester.getRect(find.text('Back from her holiday today'));
    final card = tester.getRect(find.byType(ActionItem));
    expect(button.top - reason.bottom, AppSpacing.ms);
    expect(button.width, lessThan(card.width / 2));
    expect(_ring, findsOneWidget);
  });

  testWidgets('empty helpers leave no gap', (tester) async {
    Future<double> bottomGap(List<Widget>? helpers) async {
      // Long enough that the text, not the ring, sets the card's height;
      // in a column, as in a list, so the card takes its own height.
      await _pump(
        tester,
        Column(
          children: [
            ActionItem(
              name: 'Marie Dupont',
              reason: _long,
              onResolve: () {},
              helpers: helpers,
            ),
          ],
        ),
      );
      return tester.getRect(find.byType(ActionItem)).bottom -
          tester.getRect(find.text(_long)).bottom;
    }

    expect(await bottomGap(const []), await bottomGap(null));
  });

  testWidgets('padding', (tester) async {
    await _pump(
      tester,
      ActionItem(name: 'Marie Dupont', reason: 'Say hi', onResolve: () {}),
    );

    final card = tester.getRect(find.byType(ActionItem));
    final title = tester.getRect(find.text('Marie Dupont'));
    final avatar = tester.getRect(find.text('MD'));
    expect(title.top - card.top, AppSpacing.lg);
    final face = tester.getRect(
      find
          .ancestor(of: find.text('MD'), matching: find.byType(Container))
          .first,
    );
    expect(face.left - card.left, AppSpacing.md);
    expect(avatar.left, greaterThanOrEqualTo(face.left));
  });

  testWidgets('long French reason wraps beside the controls', (tester) async {
    final reason =
        'Elle revient de vacances aujourd’hui, '
                'prends des nouvelles et propose-lui un café la semaine prochaine '
            .padRight(120, 'x');
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: reason,
        onResolve: () {},
        menu: [(label: 'Plus tard', onTap: () {})],
      ),
      width: 320,
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text(reason)).right,
      lessThanOrEqualTo(tester.getRect(_more).left),
    );
  });

  testWidgets('badge reaches the avatar', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      const ActionItem(
        name: 'Marie Dupont',
        reason: 'Say hi',
        badge: (icon: Icon(Icons.star_rounded), label: 'Customer'),
      ),
    );
    expect(find.bySemanticsLabel('Marie Dupont, Customer'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('tick: false never fills', (tester) async {
    var resolved = 0;
    await _pump(
      tester,
      ActionItem(
        name: 'Marie Dupont',
        reason: 'Say hi',
        tick: false,
        resolveLabel: 'Add to history',
        onResolve: () => resolved++,
      ),
    );

    await tester.tap(find.byTooltip('Add to history'));
    await tester.pumpAndSettle();
    expect(resolved, 1);
    expect(tester.widget<TickRing>(_ring).draws, isFalse);
  });
}
