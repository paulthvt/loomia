import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/calendar/data/follow_up_repository.dart';
import 'package:loomia/features/calendar/domain/sent_follow_up.dart';

/// What the user sent from an event (#574), oldest first.
final sentFollowUpsProvider = FutureProvider.autoDispose
    .family<List<SentFollowUp>, String>(
      (ref, eventId) => ref.watch(followUpRepositoryProvider).sent(eventId),
      retry: (error, _) => null,
    );
