import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/features/workflows/presentation/step_action_sheet.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the sheet on a step due [due]; records what it sends.
Future<List<String>> _open(
  WidgetTester tester, {
  DateTime? due,
  bool withPerson = true,
}) async {
  final calls = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showStepAction(
              context,
              title: 'Point formation',
              due: due ?? DateTime(2026, 12, 5),
              origin: 'Onboarding workflow · step 3 of 4',
              onlyFor: "For Anaïs only: the workflow doesn't change.",
              skipConfirm: 'Skip this step for Anaïs?',
              onOpenPerson: withPerson ? () => calls.add('open') : null,
              openLabel: "Open Anaïs's page",
              onSave: (title, day) async => calls.add(
                'save($title, ${day.year}-${day.month}-${day.day})',
              ),
              onSkip: () async => calls.add('skip'),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return calls;
}

Finder _what() => find.descendant(
  of: find.widgetWithText(LabeledField, 'What'),
  matching: find.byType(TextFormField),
);

void main() {
  testWidgets('says where it comes from and that only she changes', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text('Edit task'), findsOneWidget);
    expect(find.text('Onboarding workflow · step 3 of 4'), findsOneWidget);
    expect(
      find.text("For Anaïs only: the workflow doesn't change."),
      findsOneWidget,
    );
    expect(find.text("Open Anaïs's page"), findsOneWidget);
  });

  testWidgets('save sends the title and the day picked', (tester) async {
    final calls = await _open(tester);

    await tester.enterText(_what(), 'Point formation (vidéo)');
    await tester.tap(find.text('Tomorrow'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(calls, [
      'save(Point formation (vidéo), ${tomorrow.year}-${tomorrow.month}-${tomorrow.day})',
    ]);
    expect(find.text('Edit task'), findsNothing);
  });

  testWidgets('a blank title is refused', (tester) async {
    final calls = await _open(tester);

    await tester.enterText(_what(), '  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(calls, isEmpty);
    expect(find.text('Say what to do'), findsOneWidget);
  });

  testWidgets('skip asks first, then skips', (tester) async {
    final calls = await _open(tester);

    await tester.tap(find.text('Skip this step'));
    await tester.pumpAndSettle();
    expect(find.text('Skip this step for Anaïs?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Skip'));
    await tester.pumpAndSettle();

    expect(calls, ['skip']);
    expect(find.text('Edit task'), findsNothing);
  });

  testWidgets('no person: no page link', (tester) async {
    await _open(tester, withPerson: false);

    expect(find.text("Open Anaïs's page"), findsNothing);
  });
}
