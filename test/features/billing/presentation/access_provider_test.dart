import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/account.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:loomia/features/billing/data/billing.dart';
import 'package:loomia/features/billing/domain/access.dart';
import 'package:loomia/features/billing/presentation/access_provider.dart';

import '../../auth/fake_auth_repository.dart';
import '../fake_billing.dart';

const _pauline = Account(firstName: 'Pauline', email: 'p@example.com');
const _personal = Access({Entitlement.personal});

void main() {
  late FakeAuthRepository auth;
  late FakeBilling billing;
  late ProviderContainer container;

  setUp(() {
    auth = FakeAuthRepository()
      ..session = true
      ..account = _pauline
      ..userId = 'u1';
    billing = FakeBilling(next: _personal);
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        billingProvider.overrideWithValue(billing),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(auth.dispose);
    container.listen(accessProvider, (_, _) {});
  });

  Future<void> settle() async {
    await container.pump();
    await Future<void>.delayed(Duration.zero);
  }

  test('signed in: identifies the Supabase user and exposes access', () async {
    expect(await container.read(accessProvider.future), _personal);
    expect(billing.identified, ['u1']);
  });

  test('an update from RevenueCat replaces the access', () async {
    await container.read(accessProvider.future);
    billing.push(Access.none);
    await settle();
    expect(container.read(accessProvider).value, Access.none);
  });

  test('switching accounts identifies the new user, not the old', () async {
    await container.read(accessProvider.future);
    auth
      ..account = null
      ..userId = null;
    billing.next = Access.unchecked;
    auth.emit(AuthChange.signedOut);
    await settle();
    auth
      ..account = const Account(firstName: 'Marc', email: 'm@example.com')
      ..userId = 'u2';
    billing.next = Access.none;
    auth.emit(AuthChange.signedIn);
    await settle();
    expect(billing.identified, ['u1', null, 'u2']);
    expect(await container.read(accessProvider.future), Access.none);
  });

  test('an account edit does not identify again', () async {
    await container.read(accessProvider.future);
    auth.account = const Account(firstName: 'Paula', email: 'p@example.com');
    auth.emit(AuthChange.userUpdated);
    await settle();
    expect(billing.identified, ['u1']);
  });
}
