import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/contacts/data/activity_repository.dart';

/// Today's ticks so far, for the hero's "X of N done". Keyed by the day, so
/// a resume on the next day reads a new count. Disposed with Today: ticks
/// made elsewhere show once Today is opened again. No automatic retry: an
/// unknown count hides the bar, and pull to refresh asks again.
final doneTodayProvider = AsyncNotifierProvider.autoDispose
    .family<DoneToday, int, ({String? owner, DateTime day})>(
      DoneToday.new,
      retry: (error, _) => null,
    );

class DoneToday extends AsyncNotifier<int> {
  DoneToday(this.key);

  final ({String? owner, DateTime day}) key;

  /// Ticks so far. A count that saw one land while it was on its way may
  /// be the server's from before it, so it reads again (#677).
  var _ticks = 0;

  @override
  Future<int> build() async {
    final activities = ref.watch(activityRepositoryProvider);
    if (key.owner == null) return 0;
    while (true) {
      final ticks = _ticks;
      final done = await activities.doneOn(key.day);
      if (ticks == _ticks) return done;
    }
  }

  /// A tick on Today went through: counted at once, in the same frame the
  /// row leaves. An unknown count stays unknown.
  void add() {
    _ticks++;
    if (state case AsyncData(:final value)) state = AsyncData(value + 1);
  }
}
