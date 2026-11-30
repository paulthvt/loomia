import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/theme/app_theme.dart';
import 'package:loomia/features/tasks/domain/task.dart';
import 'package:loomia/features/tasks/presentation/task_row.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

Task _task({String? fromName}) => Task(
  id: '1',
  title: 'Pick her kit',
  note: null,
  dueOn: DateTime(2026, 12, 5),
  doneOn: null,
  createdAt: DateTime(2026, 11, 30),
  fromName: fromName,
);

Future<void> _pump(WidgetTester tester, Task task, {String? detail}) =>
    tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Scaffold(
          body: TaskRow(
            task: task,
            detail: detail,
            onOpen: () {},
            onToggle: () {},
          ),
        ),
      ),
    );

void main() {
  testWidgets('a task someone sent says who from', (tester) async {
    await _pump(tester, _task(fromName: 'Pauline'));

    expect(find.text('From Pauline'), findsOneWidget);
  });

  testWidgets('one of your own says nothing', (tester) async {
    await _pump(tester, _task());

    expect(find.textContaining('From'), findsNothing);
  });
}
