import 'package:flutter/foundation.dart';

/// What a subscription unlocks. The names are the RevenueCat entitlement
/// identifiers. Team products carry both, so nothing checks "personal or
/// team" (#105).
enum Entitlement { personal, team }

/// Something the app can gate.
enum Feature {
  /// Adding and editing anything. Without it the app is read-only (#110).
  edit,
}

/// The one place tiers are decided (#105 decision 2): moving a feature
/// between tiers is one line here.
const Map<Feature, Entitlement> featureEntitlements = {
  Feature.edit: Entitlement.personal,
};

/// The signed-in user's entitlements, as RevenueCat last reported them.
@immutable
class Access {
  const Access(this.entitlements, {this.trialEndsAt});

  final Set<Entitlement> entitlements;

  /// When a time-limited `personal` grant (the trial) ends; null for a
  /// subscription that renews, a lifetime grant, or no access.
  final DateTime? trialEndsAt;

  /// Access could not be checked (no key, offline, SDK error): everything
  /// stays open. Gating is client-side anyway (#105), and a network error
  /// must never lock anyone out.
  static const unchecked = Access({Entitlement.personal, Entitlement.team});

  static const none = Access({});

  bool allows(Feature feature) =>
      entitlements.contains(featureEntitlements[feature]);

  @override
  bool operator ==(Object other) =>
      other is Access &&
      setEquals(other.entitlements, entitlements) &&
      other.trialEndsAt == trialEndsAt;

  @override
  int get hashCode =>
      Object.hash(Object.hashAllUnordered(entitlements), trialEndsAt);

  @override
  String toString() => 'Access($entitlements, trialEndsAt: $trialEndsAt)';
}
