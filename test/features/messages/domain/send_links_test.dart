import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/messages/domain/send_links.dart';

void main() {
  group('whatsappNumber', () {
    test('international with +', () {
      expect(whatsappNumber('+33 6 12 34 56 78', null), '33612345678');
      expect(whatsappNumber('+33 6 12 34 56 78', 'US'), '33612345678');
    });

    test('international with 00', () {
      expect(whatsappNumber('0033612345678', null), '33612345678');
    });

    test('local with a trunk 0 takes the region code', () {
      expect(whatsappNumber('06.12.34.56.78', 'FR'), '33612345678');
      expect(whatsappNumber('06 12 34 56 78', 'BE'), '32612345678');
    });

    test('local with no known region: null', () {
      expect(whatsappNumber('06.12.34.56.78', null), isNull);
      expect(whatsappNumber('06.12.34.56.78', 'US'), isNull);
    });

    test('local without a trunk 0: null', () {
      expect(whatsappNumber('(514) 555-1234', 'CA'), isNull);
    });
  });

  test('whatsappUri encodes the text', () {
    const text = 'Salut Anaïs ! On se cale ça ? 😊\n\nPauline & co';
    expect(
      whatsappUri('33612345678', text).toString(),
      'https://wa.me/33612345678?text=${Uri.encodeComponent(text)}',
    );
  });

  test('smsUri: ?body on Android, &body on iOS', () {
    const text = 'Hi Jo & co';
    final body = Uri.encodeComponent(text);
    expect(
      smsUri('06 12 34 56 78', text, ios: false).toString(),
      'sms:0612345678?body=$body',
    );
    expect(
      smsUri('+33 6 12 34 56 78', text, ios: true).toString(),
      'sms:+33612345678&body=$body',
    );
  });

  test('dialable keeps digits and +', () {
    expect(dialable('+33 (0)6.12-34'), '+33061234');
  });
}
