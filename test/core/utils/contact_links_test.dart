import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/utils/contact_links.dart';

void main() {
  group('ContactLinks.whatsApp', () {
    // Regression: the old launcher forced Egypt's +20 onto every number,
    // so a Saudi support line opened a chat with a wrong number.
    test('never forces a +20 prefix onto a Saudi number', () {
      expect(
        ContactLinks.whatsApp('+966 55 123 4567').toString(),
        'https://wa.me/966551234567',
      );
    });

    test('every Saudi spelling becomes the same international number', () {
      for (final String phone in <String>[
        '0551234567',
        '551234567',
        '966551234567',
        '+966551234567',
        '00966551234567',
        '٠٥٥١٢٣٤٥٦٧',
      ]) {
        expect(
          ContactLinks.whatsApp(phone).toString(),
          'https://wa.me/966551234567',
          reason: phone,
        );
      }
    });

    test('a foreign number keeps its own country code', () {
      expect(
        ContactLinks.whatsApp('+20 105 550 1234').toString(),
        'https://wa.me/201055501234',
      );
      expect(
        ContactLinks.whatsApp('00201055501234').toString(),
        'https://wa.me/201055501234',
      );
    });

    test('nothing dialable is null', () {
      expect(ContactLinks.whatsApp(''), isNull);
      expect(ContactLinks.whatsApp('call us'), isNull);
    });
  });

  group('ContactLinks.phone', () {
    test('keeps the + and drops spacing', () {
      expect(
        ContactLinks.phone('+966 55 123 4567').toString(),
        'tel:+966551234567',
      );
      expect(ContactLinks.phone('920 000 000').toString(), 'tel:920000000');
    });

    test('nothing dialable is null', () {
      expect(ContactLinks.phone(' - '), isNull);
    });
  });

  group('ContactLinks.email', () {
    test('a mailto link for an address', () {
      expect(
        ContactLinks.email(' support@ssm-sa.com ').toString(),
        'mailto:support@ssm-sa.com',
      );
    });

    test('null for anything else', () {
      expect(ContactLinks.email('support'), isNull);
      expect(ContactLinks.email('a@b'), isNull);
    });
  });
}
