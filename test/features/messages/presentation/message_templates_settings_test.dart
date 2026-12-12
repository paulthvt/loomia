import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/app/router/app_router.dart';
import 'package:loomia/app/router/routes.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_harness.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_message_template_repository.dart';

const _offer = MessageTemplate(
  id: 'offer',
  name: 'Samples offer',
  body: 'Hi {first_name}!',
);
const _thanks = MessageTemplate(id: 'thanks', name: 'Thanks', body: 'Thanks');

/// Settings → Message templates, with [_offer] on Samples' step 3.
Future<
  ({FakeMessageTemplateRepository templates, FakeWorkflowRepository workflows})
>
_open(WidgetTester tester) async {
  final templates = FakeMessageTemplateRepository(const [_offer, _thanks]);
  final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples());
  final step = workflows.store.firstWhere((w) => w.id == 'samples').steps[2];
  await workflows.updateStep(
    step.id,
    label: step.label,
    days: step.days,
    loyaltySetup: false,
    messageTemplateId: 'offer',
  );
  final container = await pumpLoomia(
    tester,
    size: const Size(390, 844),
    workflows: workflows,
    messageTemplates: templates,
  );
  container.read(routerProvider).go(Routes.settingsMessageTemplates);
  await tester.pumpAndSettle();
  return (templates: templates, workflows: workflows);
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);

void main() {
  testWidgets('Settings has a Message templates row with the count', (
    tester,
  ) async {
    final container = await pumpLoomia(
      tester,
      size: const Size(390, 844),
      messageTemplates: FakeMessageTemplateRepository(const [_offer, _thanks]),
    );
    container.read(routerProvider).go(Routes.settings);
    await tester.pumpAndSettle();

    expect(find.text('2 templates'), findsOneWidget);
    await tester.tap(find.text('Message templates'));
    await tester.pumpAndSettle();
    expect(find.text('Samples offer'), findsOneWidget);
  });

  testWidgets('lists templates with the steps using them', (tester) async {
    await _open(tester);

    expect(find.text('Samples offer'), findsOneWidget);
    expect(find.text('Samples · step 3'), findsOneWidget);
    expect(find.text('Thanks'), findsOneWidget);
  });

  testWidgets('a new template saves its placeholders in the stored form', (
    tester,
  ) async {
    final (:templates, workflows: _) = await _open(tester);
    await tester.tap(find.text('New template'));
    await tester.pumpAndSettle();

    await tester.enterText(_field('Name'), 'Hello');
    await tester.enterText(_field('Text'), 'Hi ');
    await tester.tap(find.text('+ first name'));
    await tester.pump();
    expect(find.text('Hi {first name}'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(templates.calls, contains('add(Hello)'));
    expect(
      templates.store.values.firstWhere((t) => t.name == 'Hello').body,
      'Hi {first_name}',
    );
  });

  testWidgets('a chip inserts at the cursor', (tester) async {
    await _open(tester);
    await tester.tap(find.text('New template'));
    await tester.pumpAndSettle();

    await tester.enterText(_field('Text'), 'Hi');
    tester.widget<TextField>(_field('Text')).controller!.selection =
        const TextSelection.collapsed(offset: 0);
    await tester.tap(find.text('+ my first name'));
    await tester.pump();

    expect(find.text('{my first name}Hi'), findsOneWidget);
  });

  testWidgets('the WhatsApp formatting is behind the ⓘ by Text', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.text('New template'));
    await tester.pumpAndSettle();
    const formatting = 'WhatsApp: *bold*, _italic_, ~strike~';

    expect(find.textContaining('Tap one'), findsNothing);
    expect(find.text(formatting), findsNothing);
    await tester.tap(find.byTooltip(formatting));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(formatting), findsOneWidget);
  });

  testWidgets('a blank name or text cannot be saved', (tester) async {
    final (:templates, workflows: _) = await _open(tester);
    await tester.tap(find.text('New template'));
    await tester.pumpAndSettle();

    await tester.enterText(_field('Name'), 'Hello');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(templates.calls.where((c) => c.startsWith('add')), isEmpty);

    await tester.enterText(_field('Name'), '  ');
    await tester.enterText(_field('Text'), 'Hi');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(templates.calls.where((c) => c.startsWith('add')), isEmpty);
  });

  testWidgets('editing shows the labels and saves the stored form', (
    tester,
  ) async {
    final (:templates, workflows: _) = await _open(tester);
    await tester.tap(find.text('Samples offer'));
    await tester.pumpAndSettle();

    expect(find.text('Hi {first name}!'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(templates.calls, contains('update(offer, Samples offer)'));
    expect(templates.store['offer']!.body, 'Hi {first_name}!');
  });

  testWidgets('delete asks, says how many steps use it', (tester) async {
    final (:templates, :workflows) = await _open(tester);
    await tester.tap(find.text('Samples offer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete template'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Samples offer?'), findsOneWidget);
    expect(find.text('1 step uses it and goes on without it.'), findsOneWidget);
    await tester.tap(find.text('Delete template').last);
    await tester.pumpAndSettle();

    expect(templates.calls, contains('delete(offer)'));
    expect(find.text('Samples offer'), findsNothing);
  });
}
