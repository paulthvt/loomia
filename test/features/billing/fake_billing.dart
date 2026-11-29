import 'dart:async';

import 'package:loomia/features/billing/data/billing.dart';
import 'package:loomia/features/billing/domain/access.dart';

/// Answers [identify] with [next] and records who was identified; [push]
/// plays an update from RevenueCat.
class FakeBilling implements Billing {
  FakeBilling({this.next = Access.unchecked});

  Access next;
  final identified = <String?>[];
  final _changes = StreamController<Access>.broadcast();

  void push(Access access) => _changes.add(access);

  @override
  Future<Access> identify(String? userId) async {
    identified.add(userId);
    return next;
  }

  @override
  Stream<Access> get changes => _changes.stream;
}
