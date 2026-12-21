import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/core/ui/labeled_field.dart';
import 'package:loomia/features/contacts/domain/person_date.dart';
import 'package:loomia/features/contacts/presentation/date_sheet.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the sheet from a button; [results] gets what it closed with.
Future<List<DateSheetResult?>> _open(
  WidgetTester tester, {
  PersonDate? editing,
}) async {
  final results = <DateSheetResult?>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async =>
                  results.add(await showDateSheet(context, editing: editing)),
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

/// Opens the year field's picker and picks [year], scrolled to if need be.
Future<void> _pickYear(WidgetTester tester, String year) async {
  await tester.tap(
    find.descendant(
      of: find.widgetWithText(LabeledField, 'Year (optional)'),
      matching: find.byType(InputDecorator),
    ),
  );
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text(year),
    // The grid opens on 30 years ago.
    int.parse(year) < DateTime.now().year - 30 ? -100 : 100,
    scrollable: find.descendant(
      of: find.byType(YearPicker),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.tap(find.text(year));
  await tester.pumpAndSettle();
}

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;

VoidCallback? _save(WidgetTester tester) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
    .onPressed;

const _wedding = PersonDate(
  id: 'd1',
  kind: DateKind.custom,
  label: 'Wedding',
  month: 6,
  day: 15,
  year: 2011,
  remindAhead: 7,
  updatedAt: '2026-12-01T00:00:00Z',
);

void main() {
  testWidgets('a new date: Birthday, 3 days before, no delete', (tester) async {
    await _open(tester);

    expect(find.text('Add a date'), findsOneWidget);
    expect(_selected(tester, 'Birthday'), isTrue);
    expect(_selected(tester, 'Other'), isFalse);
    expect(_selected(tester, '3 days before'), isTrue);
    expect(find.text('Name it'), findsNothing);
    expect(find.byTooltip('Delete date'), findsNothing);
    expect(_save(tester), isNotNull);
  });

  testWidgets('Other needs a name before it saves', (tester) async {
    await _open(tester);

    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.text('Name it'), findsOneWidget);
    expect(find.text('Wedding'), findsOneWidget);
    expect(_save(tester), isNull);

    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();
    expect(_save(tester), isNull);

    await tester.enterText(find.byType(TextField).first, 'Wedding');
    await tester.pump();
    expect(_save(tester), isNotNull);
  });

  testWidgets('the year comes from a picker; × removes it', (tester) async {
    final results = await _open(tester);

    expect(find.byTooltip('Remove the year'), findsNothing);
    await _pickYear(tester, '1958');
    expect(find.text('1958'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove the year'));
    await tester.pump();
    expect(find.text('1958'), findsNothing);
    expect(find.byTooltip('Remove the year'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect((results.single! as DateSaved).draft.year, isNull);
  });

  testWidgets('a year picked is saved', (tester) async {
    final results = await _open(tester);

    await _pickYear(tester, '1958');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect((results.single! as DateSaved).draft.year, 1958);
  });

  testWidgets('29 February in a year without one saves the 28th', (
    tester,
  ) async {
    final results = await _open(
      tester,
      editing: const PersonDate(
        id: 'd1',
        kind: DateKind.birthday,
        month: 2,
        day: 29,
        remindAhead: 3,
        updatedAt: '2026-12-01T00:00:00Z',
      ),
    );

    expect(find.text('February 29'), findsOneWidget);
    await _pickYear(tester, '1986');
    expect(find.text('February 28'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final draft = (results.single! as DateSaved).draft;
    expect((draft.month, draft.day, draft.year), (2, 28, 1986));
  });

  testWidgets('Save returns the draft as chosen', (tester) async {
    final results = await _open(tester);

    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '  Customer since ');
    await _pickYear(tester, '2019');
    await tester.ensureVisible(find.text('A week before'));
    await tester.tap(find.text('A week before'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    expect(results, hasLength(1));
    expect((results.single! as DateSaved).draft, (
      kind: DateKind.custom,
      label: 'Customer since',
      month: now.month,
      day: now.day,
      year: 2019,
      remindAhead: 7,
    ));
  });

  testWidgets('editing keeps its values; a birthday drops the name', (
    tester,
  ) async {
    final results = await _open(tester, editing: _wedding);

    expect(find.text('Edit the date'), findsOneWidget);
    expect(_selected(tester, 'Other'), isTrue);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'Wedding',
    );
    expect(find.text('June 15'), findsOneWidget);
    expect(find.text('2011'), findsOneWidget);
    expect(_selected(tester, 'A week before'), isTrue);

    await tester.tap(find.text('Birthday'));
    await tester.tap(find.text('No reminder'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect((results.single! as DateSaved).draft, (
      kind: DateKind.birthday,
      label: null,
      month: 6,
      day: 15,
      year: 2011,
      remindAhead: null,
    ));
  });

  testWidgets('the day comes from the picker, in the year picked', (
    tester,
  ) async {
    final results = await _open(tester);

    await _pickYear(tester, '1986');
    await tester.tap(find.byIcon(Icons.calendar_today_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('1'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final draft = (results.single! as DateSaved).draft;
    expect(
      (draft.month, draft.day, draft.year),
      (DateTime.now().month, 1, 1986),
    );
  });

  testWidgets('Cancel returns nothing', (tester) async {
    final results = await _open(tester, editing: _wedding);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(results, [null]);
  });

  testWidgets('Delete asks, then returns DateDeleted', (tester) async {
    final results = await _open(tester, editing: _wedding);

    await tester.tap(find.byTooltip('Delete date'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this date?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(results.single, isA<DateDeleted>());
  });
}
