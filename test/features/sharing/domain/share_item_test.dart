import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/sharing/domain/share_item.dart';

void main() {
  test('goals and tasks round-trip', () {
    expect(ShareItem.parse('tasks'), ShareItem.tasks);
    expect(ShareItem.parse('goals'), ShareItem.goals);
    expect(ShareItem.goals.stored, 'goals');
    expect(ShareItem.tasks.stored, 'tasks');
  });

  test('accepting shares goals, activity targets and tasks', () {
    expect(acceptDefaults, {
      ShareItem.goals,
      ShareItem.activityTargets,
      ShareItem.tasks,
    });
  });
}
