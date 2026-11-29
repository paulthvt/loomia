import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:loomia/features/billing/data/billing_config.dart';
import 'package:loomia/features/billing/domain/access.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// The only RevenueCat code (docs/architecture.md → Billing).
///
/// RevenueCat owns access; its customer ID is the Supabase user ID. Nothing
/// here throws: when access can't be checked, the answer is
/// [Access.unchecked].
class Billing {
  Billing({String? apiKey}) : _key = apiKey ?? _platformKey();

  final String _key;
  var _configured = false;
  final _changes = StreamController<Access>.broadcast();

  /// Every update RevenueCat sends after [identify]: a grant from the
  /// dashboard, a renewal, an expiry.
  Stream<Access> get changes =>
      _key.isEmpty ? const Stream.empty() : _changes.stream;

  /// Follows the signed-in user: [userId] is the Supabase user ID, null after
  /// sign-out. Returns that user's access.
  Future<Access> identify(String? userId) async {
    if (_key.isEmpty) return Access.unchecked;
    try {
      if (userId == null) {
        if (_configured && !await Purchases.isAnonymous) {
          await Purchases.logOut();
        }
        return Access.unchecked;
      }
      if (!_configured) {
        await Purchases.configure(
          PurchasesConfiguration(_key)..appUserID = userId,
        );
        _configured = true;
        Purchases.addCustomerInfoUpdateListener(
          (info) => _changes.add(_logged(accessFrom(info))),
        );
        return _logged(accessFrom(await Purchases.getCustomerInfo()));
      }
      return _logged(accessFrom((await Purchases.logIn(userId)).customerInfo));
    } on Object catch (error) {
      _log.info('access unchecked', error);
      return Access.unchecked;
    }
  }

  /// Debug builds print it; release keeps `fine` out of Sentry.
  static Access _logged(Access access) {
    _log.fine('$access');
    return access;
  }

  static String _platformKey() {
    if (kIsWeb) return BillingConfig.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => BillingConfig.android,
      TargetPlatform.iOS => BillingConfig.ios,
      _ => '',
    };
  }
}

/// The active entitlements the app knows; any other identifier is ignored.
Access accessFrom(CustomerInfo info) {
  final known = Entitlement.values.asNameMap();
  final active = info.entitlements.active;
  final personal = active[Entitlement.personal.name];
  final expiration = personal?.expirationDate;
  final ends = expiration == null ? null : DateTime.parse(expiration).toUtc();
  final limited =
      personal != null &&
      (personal.store == Store.promotional ||
          personal.periodType == PeriodType.trial);
  return Access(
    {for (final id in active.keys) ?known[id]},
    trialEndsAt: limited && ends != null && ends.isBefore(_lifetime)
        ? ends
        : null,
  );
}

/// A dashboard Lifetime grant arrives as an end date 200 years out, not as
/// none; anything past this is lifetime.
final _lifetime = DateTime.utc(2200);

final billingProvider = Provider<Billing>((ref) => Billing());

final _log = Logger('billing');
