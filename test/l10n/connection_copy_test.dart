import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/l10n/app_localizations_en.dart';
import 'package:loomia/l10n/app_localizations_fr.dart';

/// Accepting an invite connects, with goals as one switch (#574): the push
/// and its setting don't promise goals.
void main() {
  test('the accepted push says the invite was accepted', () {
    expect(
      AppLocalizationsEn().pushShareAccepted('Marie'),
      'Marie accepted your invite',
    );
    expect(
      AppLocalizationsFr().pushShareAccepted('Marie'),
      'Marie a accepté ton invitation',
    );
  });

  test('the notification setting says the same', () {
    expect(
      AppLocalizationsEn().notificationsSharingBody,
      'When someone accepts your invite.',
    );
  });
}
