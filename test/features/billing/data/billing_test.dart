import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/billing/data/billing.dart';
import 'package:loomia/features/billing/domain/access.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

EntitlementInfo _entitlement(
  String id, {
  bool active = true,
  Store store = Store.playStore,
  PeriodType periodType = PeriodType.normal,
  String? expirationDate,
}) => EntitlementInfo(
  id,
  active,
  store != Store.promotional,
  '2026-11-01T12:00:00Z',
  '2026-11-01T12:00:00Z',
  'product',
  false,
  store: store,
  periodType: periodType,
  expirationDate: expirationDate,
);

CustomerInfo _customer(List<EntitlementInfo> entitlements) => CustomerInfo(
  EntitlementInfos(
    {for (final e in entitlements) e.identifier: e},
    {
      for (final e in entitlements)
        if (e.isActive) e.identifier: e,
    },
  ),
  const {},
  const [],
  const [],
  const [],
  '2026-11-01T12:00:00Z',
  'user-1',
  const {},
  '2026-11-29T12:00:00Z',
);

void main() {
  group('accessFrom', () {
    test('lifetime promotional personal: personal, no trial end', () {
      // What the dashboard's Lifetime grant really sends: 200 years out.
      final access = accessFrom(
        _customer([
          _entitlement(
            'personal',
            store: Store.promotional,
            expirationDate: '2226-10-12T10:51:26Z',
          ),
        ]),
      );
      expect(access, const Access({Entitlement.personal}));
    });

    test('30-day promotional personal: trial ends at its expiration', () {
      final access = accessFrom(
        _customer([
          _entitlement(
            'personal',
            store: Store.promotional,
            expirationDate: '2027-01-01T12:00:00Z',
          ),
        ]),
      );
      expect(access.entitlements, {Entitlement.personal});
      expect(access.trialEndsAt, DateTime.utc(2027, 1, 1, 12));
    });

    test('store trial: trial ends at its expiration', () {
      final access = accessFrom(
        _customer([
          _entitlement(
            'personal',
            periodType: PeriodType.trial,
            expirationDate: '2027-01-01T12:00:00Z',
          ),
        ]),
      );
      expect(access.trialEndsAt, DateTime.utc(2027, 1, 1, 12));
    });

    test('renewing subscription has no trial end', () {
      final access = accessFrom(
        _customer([
          _entitlement('personal', expirationDate: '2027-01-01T12:00:00Z'),
        ]),
      );
      expect(access, const Access({Entitlement.personal}));
    });

    test('paid team subscription carries both entitlements', () {
      final access = accessFrom(
        _customer([_entitlement('personal'), _entitlement('team')]),
      );
      expect(access, const Access({Entitlement.personal, Entitlement.team}));
    });

    test('unknown entitlement is ignored', () {
      final access = accessFrom(
        _customer([_entitlement('personal'), _entitlement('pro')]),
      );
      expect(access.entitlements, {Entitlement.personal});
    });

    test('expired entitlement gives no access', () {
      final access = accessFrom(
        _customer([_entitlement('personal', active: false)]),
      );
      expect(access, Access.none);
    });
  });

  group('Billing without a key', () {
    test('identify answers unchecked without the SDK', () async {
      expect(await Billing(apiKey: '').identify('user-1'), Access.unchecked);
    });

    test('signing out answers unchecked without the SDK', () async {
      expect(await Billing(apiKey: '').identify(null), Access.unchecked);
    });

    test('changes stay empty', () async {
      expect(await Billing(apiKey: '').changes.isEmpty, isTrue);
    });
  });
}
