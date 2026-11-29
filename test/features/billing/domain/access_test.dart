import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/billing/domain/access.dart';

void main() {
  test('personal allows edit', () {
    expect(const Access({Entitlement.personal}).allows(Feature.edit), isTrue);
  });

  test('no entitlement does not allow edit', () {
    expect(Access.none.allows(Feature.edit), isFalse);
  });

  test('unchecked allows every feature', () {
    for (final feature in Feature.values) {
      expect(Access.unchecked.allows(feature), isTrue);
    }
  });

  test('every feature has an entitlement', () {
    expect(featureEntitlements.keys.toSet(), Feature.values.toSet());
  });

  test('equal access compares equal', () {
    expect(
      Access(const {Entitlement.personal}, trialEndsAt: DateTime.utc(2027)),
      Access(const {Entitlement.personal}, trialEndsAt: DateTime.utc(2027)),
    );
  });
}
