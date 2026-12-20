import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_colors.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/contacts/presentation/stage_filter.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// The glyph's colour on the Team chip, with [value] picked, on the hero.
Future<Color?> _teamGlyph(WidgetTester tester, Set<Stage> value) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => Theme(
            data: AppTheme.heroChips(context),
            child: StageFilter(value: value, onChanged: (_) {}),
          ),
        ),
      ),
    ),
  );
  final glyph = find.descendant(
    of: find.widgetWithText(FilterChip, 'Team'),
    matching: find.byIcon(Icons.group_outlined),
  );
  return IconTheme.of(tester.element(glyph)).color;
}

void main() {
  testWidgets('on the hero, the glyph follows the label: onHero, then '
      'onHeroFill once picked', (tester) async {
    expect(await _teamGlyph(tester, const {}), LoomiaColors.dark.onHero);
    expect(
      await _teamGlyph(tester, const {Stage.team}),
      LoomiaColors.dark.onHeroFill,
    );
  });
}
