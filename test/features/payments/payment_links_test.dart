import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/features/payments/domain/payment_links.dart';

void main() {
  group('isCallback', () {
    test('recognises the return link, whatever it carries', () {
      for (final String url in <String>[
        'ssmapp://payment',
        'ssmapp://payment?status=paid&payment_id=u&type=order&id=1&order_id=1',
        'ssmapp://payment/?status=failed',
        'SSMAPP://payment?status=pending',
      ]) {
        expect(PaymentLinks.isCallback(url), isTrue, reason: url);
      }
    });

    test('is not fooled by a page that mentions it', () {
      for (final String? url in <String?>[
        null,
        '',
        'https://evil.example/?next=ssmapp://payment',
        'https://payment/ssmapp',
        'ssmapp://other',
        'ssmapp2://payment',
      ]) {
        expect(PaymentLinks.isCallback(url), isFalse, reason: '$url');
      }
    });
  });

  group('appLink', () {
    test("a bank's own link is opened as it is", () {
      expect(PaymentLinks.appLink('mybank://approve?ref=1'), (
        app: Uri.parse('mybank://approve?ref=1'),
        web: null,
      ));
    });

    test('an Android intent opens the link it wraps, or its web page', () {
      expect(
        PaymentLinks.appLink(
          'intent://approve?ref=1#Intent;scheme=mybank;package=com.mybank;'
          'S.browser_fallback_url=https%3A%2F%2Fbank.example%2Fweb;end',
        ),
        (
          app: Uri.parse('mybank://approve?ref=1'),
          web: Uri.parse('https://bank.example/web'),
        ),
      );
    });

    test('an intent wrapping a secure page stays in the payment page', () {
      expect(
        PaymentLinks.appLink(
          'intent://bank.example/3ds#Intent;scheme=https;end',
        ),
        (app: null, web: Uri.parse('https://bank.example/3ds')),
      );
    });

    test('opens nothing insecure, local, ours, or malformed', () {
      for (final String? url in <String?>[
        null,
        '',
        'https://checkout.moyasar.com/1',
        'http://bank.example',
        'javascript:alert(1)',
        'file:///etc/hosts',
        'content://contacts',
        'sms:123?body=hi',
        'ssmapp://other',
        'intent://x',
        'intent://x#Intent;package=com.mybank;end',
        'intent://x#Intent;scheme=file;end',
        'intent://x#Intent;scheme=javascript;end',
        'intent://x#Intent;scheme=intent;end',
        'intent://x#Intent;S.browser_fallback_url=http%3A%2F%2Fb.example;end',
        'intent://x#Intent;S.browser_fallback_url=%E0%A4%A;end',
      ]) {
        expect(
          PaymentLinks.appLink(url),
          (app: null, web: null),
          reason: '$url',
        );
      }
    });
  });

  group('isAllowed', () {
    test('secure pages and the inline documents their frames use', () {
      for (final String url in <String>[
        'https://checkout.moyasar.com/invoices/1',
        'https://acs.bank.example/3ds',
        'about:blank',
        'about:srcdoc',
        'data:text/html,hi',
        'blob:https://checkout.moyasar.com/1',
      ]) {
        expect(PaymentLinks.isAllowed(url), isTrue, reason: url);
      }
    });

    test('nothing insecure, local, or that opens another app', () {
      for (final String url in <String>[
        'http://checkout.moyasar.com/invoices/1',
        'javascript:alert(1)',
        'file:///data/data/app/shared_prefs/x.xml',
        'content://contacts',
        'intent://pay#Intent;end',
        'tel:123',
        '',
      ]) {
        expect(PaymentLinks.isAllowed(url), isFalse, reason: url);
      }
    });
  });
}
