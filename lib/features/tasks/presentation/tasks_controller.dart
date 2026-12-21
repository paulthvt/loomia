import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/tasks/data/task_repository.dart';
import 'package:loomia/features/tasks/domain/task.dart';

/// One account's tasks, `tasksProvider(account?.email)`, unordered. Keyed by
/// account for the same reason as `peopleProvider`. No automatic retry: a
/// failed load shows its error with Try again.
final tasksProvider =
    AsyncNotifierProvider.family<TasksController, List<Task>, String?>(
      TasksController.new,
      retry: (error, _) => null,
    );

class TasksController extends AsyncNotifier<List<Task>> {
  TasksController(this.owner);

  /// The email of the account; null when signed out.
  final String? owner;

  @override
  Future<List<Task>> build() async {
    final repository = ref.watch(taskRepositoryProvider);
    if (owner == null) return const [];
    // A tick that lands while this reads may be missing from its answer: a
    // patch on the way means the answer is older, so it reads again.
    while (true) {
      final seen = state.value;
      final tasks = await repository.list();
      if (identical(seen, state.value)) return tasks;
    }
  }

  /// Saves a new task; the list shows it without a reload. Throws
  /// `PeopleFailure`, and then the list stays as it was.
  Future<Task> add(TaskDraft draft, {String? eventId, String? personId}) async {
    final task = await ref
        .read(taskRepositoryProvider)
        .add(draft, eventId: eventId, personId: personId);
    _put(task);
    return task;
  }

  /// Saves [id] as [draft]. Throws `PeopleFailure`.
  ///
  /// [about] changes who it is about (`(personId: null)`: no one); without
  /// it, the task keeps its person.
  Future<Task> save(
    String id,
    TaskDraft draft, {
    ({String? personId})? about,
  }) async {
    final kept = state.value?.where((t) => t.id == id).firstOrNull?.personId;
    final task = await ref
        .read(taskRepositoryProvider)
        .update(id, draft, personId: about == null ? kept : about.personId);
    _put(task);
    return task;
  }

  /// Marks [task] done on [on], or reopens it when [on] is null. When the
  /// task was deleted behind the controller's back, removes it from the state,
  /// no throw. Throws `PeopleFailure`, and then the task stays.
  ///
  /// A repeating task goes through the server's functions, which add or
  /// delete its next one, then the list is read again.
  Future<void> setDone(Task task, DateTime? on) async {
    if (task.repeat != null) {
      final repository = ref.read(taskRepositoryProvider);
      await (on == null
          ? repository.undo(task.id)
          : repository.complete(task.id, on));
      await _reload();
      return;
    }
    final updated = await ref.read(taskRepositoryProvider).setDone(task.id, on);
    if (!ref.mounted) return;
    if (updated == null) {
      state = AsyncData([
        for (final t in state.value ?? const <Task>[])
          if (t.id != task.id) t,
      ]);
    } else {
      _put(updated);
    }
  }

  /// Deletes a repeating [task]: alone, the next one is made as of [on];
  /// with [following], the repeat ends. Throws `PeopleFailure`.
  Future<void> removeRepeating(
    Task task, {
    required DateTime on,
    required bool following,
  }) async {
    await ref
        .read(taskRepositoryProvider)
        .deleteRepeating(task.id, on: on, following: following);
    await _reload();
  }

  Future<void> _reload() async {
    if (!ref.mounted) return;
    final tasks = await ref.read(taskRepositoryProvider).list();
    if (ref.mounted) state = AsyncData(tasks);
  }

  /// Throws `PeopleFailure`, and then the task stays.
  Future<void> remove(String id) async {
    await ref.read(taskRepositoryProvider).delete(id);
    if (!ref.mounted) return;
    state = AsyncData([
      for (final task in state.value ?? const <Task>[])
        if (task.id != id) task,
    ]);
  }

  void _put(Task saved) {
    if (!ref.mounted) return;
    state = AsyncData([
      for (final task in state.value ?? const <Task>[])
        if (task.id != saved.id) task,
      saved,
    ]);
  }
}
