import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/contacts/domain/people_failure.dart';
import 'package:loomia/features/contacts/domain/person.dart';
import 'package:loomia/features/workflows/data/workflow_repository.dart';

void main() {
  Map<String, dynamic> row({String stage = 'prospect'}) => {
    'id': 'w1',
    'stage': stage,
    'name': 'Samples',
    'is_default': true,
    'repeats': true,
    'workflow_step': [
      {
        'id': 's2',
        'position': 2.5,
        'label': 'Send the samples',
        'days': 1,
        'note': null,
        'loyalty_setup': true,
        'event_workflow_id': 'unboxing',
      },
      {
        'id': 's1',
        'position': 1,
        'label': 'Send a first message',
        'days': 0,
        'note': 'Keep it short',
        'loyalty_setup': false,
      },
    ],
  };

  test('reads a workflow with its steps, sorted, positions as numbers', () {
    final workflow = workflowFromRow(row());

    expect(workflow.stage, Stage.prospect);
    expect(workflow.isDefault, isTrue);
    expect(workflow.repeats, isTrue);
    expect([for (final s in workflow.steps) s.id], ['s1', 's2']);
    expect(workflow.steps.last.position, 2.5);
    expect(workflow.steps.first.note, 'Keep it short');
  });

  test('reads which step is a loyalty setup', () {
    final workflow = workflowFromRow(row());

    expect([for (final s in workflow.steps) s.loyaltySetup], [false, true]);
  });

  test('reads each step\'s message template', () {
    final workflow = workflowFromRow({
      ...row(),
      'workflow_step': [
        {
          ...(row()['workflow_step'] as List).first as Map<String, dynamic>,
          'message_template_id': 't1',
        },
        (row()['workflow_step'] as List).last,
      ],
    });

    expect([for (final s in workflow.steps) s.messageTemplateId], [null, 't1']);
  });

  test('reads which step is an event step', () {
    final workflow = workflowFromRow(row());

    expect(
      [for (final s in workflow.steps) s.eventWorkflowId],
      [null, 'unboxing'],
    );
    expect(workflow.steps.last.isEvent, isTrue);
  });

  test('reads what comes next; none without the embed', () {
    expect(
      workflowFromRow({
        ...row(),
        'workflow_next': [
          {'next_workflow_id': 'check'},
          {'next_workflow_id': 'invite'},
        ],
      }).next,
      ['check', 'invite'],
    );
    expect(workflowFromRow(row()).next, isEmpty);
  });

  test('an unknown stage is an unknown failure', () {
    expect(
      () => workflowFromRow(row(stage: 'vip')),
      throwsA(PeopleFailure.unknown),
    );
  });
}
