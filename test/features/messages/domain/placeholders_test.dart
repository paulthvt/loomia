import 'package:flutter_test/flutter_test.dart';
import 'package:loomia/features/messages/domain/placeholders.dart';

void main() {
  const fr = {
    MessagePlaceholder.firstName: 'prénom',
    MessagePlaceholder.fullName: 'nom complet',
    MessagePlaceholder.myFirstName: 'mon prénom',
  };

  group('fillTemplate', () {
    test('fills all three', () {
      expect(
        fillTemplate(
          'Hi {first_name} ({full_name}), {my_first_name}',
          firstName: 'Anaïs',
          fullName: 'Anaïs Durand',
          myFirstName: 'Pauline',
        ),
        'Hi Anaïs (Anaïs Durand), Pauline',
      );
    });

    test('single-word name', () {
      expect(
        fillTemplate(
          '{full_name}',
          firstName: 'Anaïs',
          fullName: 'Anaïs',
          myFirstName: '',
        ),
        'Anaïs',
      );
    });

    test('empty value collapses spaces', () {
      expect(
        fillTemplate(
          'Hi {first_name} !\n\n{my_first_name}',
          firstName: 'Jo',
          fullName: 'Jo',
          myFirstName: '',
        ),
        'Hi Jo !',
      );
      expect(
        fillTemplate(
          'Thanks {my_first_name} for this',
          firstName: 'Jo',
          fullName: 'Jo',
          myFirstName: '',
        ),
        'Thanks for this',
      );
    });

    test('keeps the lines it was written with', () {
      expect(
        fillTemplate(
          'Hi {first_name}!\n\nSee you,\n{my_first_name}',
          firstName: 'Jo',
          fullName: 'Jo',
          myFirstName: 'Pauline',
        ),
        'Hi Jo!\n\nSee you,\nPauline',
      );
    });

    test('unknown braces stay', () {
      expect(
        fillTemplate(
          'Only {price} today',
          firstName: 'Jo',
          fullName: 'Jo',
          myFirstName: 'P',
        ),
        'Only {price} today',
      );
    });
  });

  group('shown and stored', () {
    test('toShown uses the labels', () {
      expect(
        toShown('Salut {first_name} ! {my_first_name}', fr),
        'Salut {prénom} ! {mon prénom}',
      );
    });

    test('round trip', () {
      const stored = '{first_name} {full_name} {my_first_name} {price}';
      expect(toStored(toShown(stored, fr), fr), stored);
    });

    test('longest label first', () {
      expect(toStored('{mon prénom}', fr), '{my_first_name}');
    });

    test('the stored token also saves as itself', () {
      expect(toStored('{first_name}', fr), '{first_name}');
    });
  });
}
