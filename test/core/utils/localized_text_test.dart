import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/json_readers.dart';
import 'package:ssm/core/utils/localized_text.dart';

void main() {
  group('LocalizedText.resolve', () {
    const LocalizedText both = LocalizedText.translated(<String, String>{
      'ar': 'قيد التوصيل',
      'en': 'Out for delivery',
    });

    test('picks the asked language', () {
      expect(both.resolve('en'), 'Out for delivery');
      expect(both.resolve('ar'), 'قيد التوصيل');
    });

    test('an unknown language falls back to Arabic, then English', () {
      expect(both.resolve('fr'), 'قيد التوصيل');
      expect(
        const LocalizedText.translated(<String, String>{
          'en': 'Delivered',
        }).resolve('ar'),
        'Delivered',
      );
    });

    test('a plain label reads the same in every language', () {
      expect(
        const LocalizedText.plain('تم التسليم').resolve('en'),
        'تم التسليم',
      );
    });
  });

  group('jsonLocalizedText', () {
    test('reads a string or an {ar, en} map', () {
      expect(
        jsonLocalizedText('  قيد التوصيل '),
        const LocalizedText.plain('قيد التوصيل'),
      );
      expect(
        jsonLocalizedText(<String, dynamic>{'AR': 'أ', 'en': 'A', 'x': 3}),
        const LocalizedText.translated(<String, String>{'ar': 'أ', 'en': 'A'}),
      );
    });

    test('null for blank, missing or unusable values', () {
      expect(jsonLocalizedText(null), isNull);
      expect(jsonLocalizedText('  '), isNull);
      expect(jsonLocalizedText(<String, dynamic>{'ar': ''}), isNull);
      expect(jsonLocalizedText(42), isNull);
    });
  });

  group('jsonTrailingId', () {
    test('the last number of a path', () {
      expect(jsonTrailingId('/customer/pharmacy-requests/13'), 13);
      expect(jsonTrailingId('customer/parcels/23/'), 23);
      expect(jsonTrailingId('/orders/100089?tab=items#top'), 100089);
    });

    test('null when the path does not end in one', () {
      expect(jsonTrailingId('/customer/parcels/23/tracking'), isNull);
      expect(jsonTrailingId(null), isNull);
      expect(jsonTrailingId(''), isNull);
    });
  });
}
