import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/billing/data/billing.dart';
import 'package:loomia/features/billing/domain/access.dart';

/// The signed-in Supabase user's ID, null when signed out. Recomputed on every
/// auth change; an equal value doesn't notify, so an account edit doesn't
/// reach RevenueCat.
final userIdProvider = Provider<String?>((ref) {
  ref.watch(accountProvider);
  return ref.read(authRepositoryProvider).userId;
});

/// What the signed-in user may do, as RevenueCat reports it.
///
/// Listens before identifying: RevenueCat can send an update straight after
/// its first answer, and an `async*` body would subscribe too late for it.
final accessProvider = StreamProvider<Access>((ref) {
  final billing = ref.watch(billingProvider);
  final controller = StreamController<Access>();
  final updates = billing.changes.listen(controller.add);
  unawaited(
    billing.identify(ref.watch(userIdProvider)).then((access) {
      if (!controller.isClosed) controller.add(access);
    }),
  );
  ref.onDispose(() {
    unawaited(updates.cancel());
    unawaited(controller.close());
  });
  return controller.stream;
});
