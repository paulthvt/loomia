import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/auth/data/auth_repository.dart';
import 'package:loomia/features/auth/domain/auth_change.dart';
import 'package:loomia/features/auth/presentation/link_failed_notice.dart';
import 'package:loomia/l10n/app_localizations.dart';
import 'package:loomia/l10n/localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_auth_repository.dart';

void main() {
  testWidgets('says so when an email link could not sign in', (tester) async {
    final fake = FakeAuthRepository();
    addTearDown(fake.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(fake)],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => LinkFailedNotice(child: child!),
          home: const Scaffold(),
        ),
      ),
    );

    fake.emit(AuthChange.signedOut);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);

    fake.emit(AuthChange.linkFailed);
    await tester.pump(); // the event
    await tester.pump(); // the SnackBar
    expect(
      find.textContaining("That sign-in didn't go through"),
      findsOneWidget,
    );
  });
}
