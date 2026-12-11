import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';
import 'package:loomia/features/contacts/data/people_repository.dart';
import 'package:loomia/features/messages/data/message_template_repository.dart';
import 'package:loomia/features/messages/domain/message_template.dart';
import 'package:loomia/features/messages/presentation/message_templates_controller.dart';
import 'package:loomia/features/workflows/data/workflow_repository.dart';
import 'package:loomia/features/workflows/presentation/workflows_controller.dart';

import '../../auth/fake_auth_repository.dart';
import '../../contacts/fake_activity_repository.dart';
import '../../contacts/fake_people_repository.dart';
import '../../workflows/fake_workflow_repository.dart';
import '../fake_message_template_repository.dart';

const _owner = 'p@example.com';

typedef _World = ({
  ProviderContainer container,
  FakeWorkflowRepository workflows,
  FakeMessageTemplateRepository templates,
});

_World _world(FakeMessageTemplateRepository templates, {String? locale}) {
  final auth = FakeAuthRepository()
    ..session = true
    ..account = Account(firstName: 'Pauline', email: _owner, locale: locale);
  addTearDown(auth.dispose);
  final workflows = FakeWorkflowRepository(FakeWorkflowRepository.samples());
  final container = ProviderContainer.test(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      peopleRepositoryProvider.overrideWithValue(FakePeopleRepository()),
      activityRepositoryProvider.overrideWithValue(FakeActivityRepository()),
      workflowRepositoryProvider.overrideWithValue(workflows),
      messageTemplateRepositoryProvider.overrideWithValue(templates),
    ],
  );
  return (container: container, workflows: workflows, templates: templates);
}

void main() {
  test('seeds after the workflows have, in the account language', () async {
    final world = _world(FakeMessageTemplateRepository(), locale: 'fr');
    final gate = world.workflows.seedGate = Completer<void>();

    final loading = world.container.read(
      messageTemplatesProvider(_owner).future,
    );
    await Future<void>.delayed(Duration.zero);
    expect(world.templates.calls, isEmpty);

    gate.complete();
    await loading;
    expect(world.workflows.calls.first, 'seed(fr)');
    expect(world.templates.calls, ['seed(fr)', 'list']);
  });

  test(
    'a first seed reloads the workflows: steps show their template',
    () async {
      final world = _world(FakeMessageTemplateRepository());
      world.container.listen(workflowsProvider(_owner), (_, _) {});

      await world.container.read(messageTemplatesProvider(_owner).future);
      await world.container.read(workflowsProvider(_owner).future);

      expect(world.workflows.calls.where((c) => c == 'list()').length, 2);
    },
  );

  test('already seeded: the workflows load once', () async {
    final world = _world(FakeMessageTemplateRepository()..seeded = true);
    world.container.listen(workflowsProvider(_owner), (_, _) {});

    await world.container.read(messageTemplatesProvider(_owner).future);
    await world.container.read(workflowsProvider(_owner).future);

    expect(world.workflows.calls.where((c) => c == 'list()').length, 1);
  });

  test('signed out is empty, nothing asked', () async {
    final world = _world(FakeMessageTemplateRepository());

    expect(
      await world.container.read(messageTemplatesProvider(null).future),
      isEmpty,
    );
    expect(world.templates.calls, isEmpty);
  });

  test('sorted by name, accents and case ignored', () async {
    final world = _world(
      FakeMessageTemplateRepository(const [
        MessageTemplate(id: 's', name: 'samples', body: 'x'),
        MessageTemplate(id: 'e', name: 'Échantillons', body: 'x'),
        MessageTemplate(id: 'b', name: 'Bilan', body: 'x'),
      ]),
    );

    final list = await world.container.read(
      messageTemplatesProvider(_owner).future,
    );

    expect([for (final t in list) t.id], ['b', 'e', 's']);
  });

  test('an edit reloads the templates and the workflows', () async {
    final world = _world(
      FakeMessageTemplateRepository(const [
        MessageTemplate(id: 'b', name: 'Bilan', body: 'x'),
      ])..seeded = true,
    );
    world.container.listen(workflowsProvider(_owner), (_, _) {});
    final templates = messageTemplatesProvider(_owner);
    await world.container.read(templates.future);
    final listsBefore = world.workflows.calls
        .where((c) => c == 'list()')
        .length;

    await world.container
        .read(templates.notifier)
        .edit((repository) => repository.delete('b'));

    expect(await world.container.read(templates.future), isEmpty);
    await world.container.read(workflowsProvider(_owner).future);
    expect(
      world.workflows.calls.where((c) => c == 'list()').length,
      listsBefore + 1,
    );
  });

  test('findTemplate: by id, null for none or a deleted one', () {
    const all = [MessageTemplate(id: 'b', name: 'Bilan', body: 'x')];

    expect(findTemplate(all, 'b')?.name, 'Bilan');
    expect(findTemplate(all, 'gone'), isNull);
    expect(findTemplate(all, null), isNull);
  });

  test('templateFromRow reads a row', () {
    final template = templateFromRow({
      'id': 't',
      'name': 'Hello',
      'body': 'Hi {first_name}',
    });

    expect(
      (template.id, template.name, template.body),
      ('t', 'Hello', 'Hi {first_name}'),
    );
  });
}
