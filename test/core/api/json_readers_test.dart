import 'package:ssm/core/api/json_readers.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('jsonInt', () {
    test('reads ints, whole doubles and numeric strings', () {
      expect(jsonInt(7), 7);
      expect(jsonInt(7.0), 7);
      expect(jsonInt(' 7 '), 7);
    });

    test('is null for anything else', () {
      expect(jsonInt('seven'), isNull);
      expect(jsonInt(null), isNull);
      expect(jsonInt(<int>[7]), isNull);
    });
  });

  group('jsonDouble — non-finite', () {
    test('is null for NaN and infinities, as numbers or strings', () {
      expect(jsonDouble(double.nan), isNull);
      expect(jsonDouble(double.infinity), isNull);
      expect(jsonDouble('NaN'), isNull);
      expect(jsonDouble('-Infinity'), isNull);
    });
  });

  group('jsonInt — non-finite', () {
    test('is null for an infinite number instead of throwing', () {
      expect(jsonInt(double.infinity), isNull);
      expect(jsonInt(double.nan), isNull);
    });
  });

  group('jsonDouble', () {
    test('reads numbers and numeric strings', () {
      expect(jsonDouble(24.71), 24.71);
      expect(jsonDouble(24), 24.0);
      expect(jsonDouble('24.7100'), 24.71);
    });

    test('is null for a non-numeric string', () {
      expect(jsonDouble('north'), isNull);
    });
  });

  group('jsonString', () {
    test('trims', () {
      expect(jsonString('  Sara '), 'Sara');
    });

    test('is null when blank or not a string', () {
      expect(jsonString('   '), isNull);
      expect(jsonString(7), isNull);
    });
  });

  group('jsonHttpUrl', () {
    test('keeps absolute http and https URLs', () {
      expect(
        jsonHttpUrl('https://cdn.example.com/store/logo.png'),
        'https://cdn.example.com/store/logo.png',
      );
      expect(
        jsonHttpUrl(' http://example.com/a.png '),
        'http://example.com/a.png',
      );
    });

    test('is null for a bare file name or another scheme', () {
      expect(jsonHttpUrl('2024-01-01-logo.png'), isNull);
      expect(jsonHttpUrl('file:///tmp/logo.png'), isNull);
      expect(jsonHttpUrl(null), isNull);
    });
  });

  group('jsonBool', () {
    test('reads booleans, 0/1 and their string forms', () {
      expect(jsonBool(true), isTrue);
      expect(jsonBool(1), isTrue);
      expect(jsonBool('0'), isFalse);
      expect(jsonBool('false'), isFalse);
    });

    test('is null for anything else', () {
      expect(jsonBool('open'), isNull);
      expect(jsonBool(null), isNull);
    });
  });

  group('jsonGeoPoint', () {
    const GeoPoint turbah = GeoPoint(latitude: 21.2146, longitude: 41.633);

    test('reads latitude / longitude, as numbers or strings', () {
      expect(
        jsonGeoPoint(<String, dynamic>{
          'latitude': '21.2146',
          'longitude': 41.633,
        }),
        turbah,
      );
    });

    test('reads lat / lng', () {
      expect(
        jsonGeoPoint(<String, dynamic>{'lat': 21.2146, 'lng': 41.633}),
        turbah,
      );
    });

    test('reads a point sent JSON-encoded in a string', () {
      expect(jsonGeoPoint('{"latitude":21.2146,"longitude":41.633}'), turbah);
    });

    test('is null for 0,0, out-of-range or missing coordinates', () {
      expect(jsonGeoPoint(<String, dynamic>{'lat': 0, 'lng': 0}), isNull);
      expect(jsonGeoPoint(<String, dynamic>{'lat': 91, 'lng': 41}), isNull);
      expect(jsonGeoPoint(<String, dynamic>{'lat': 21, 'lng': 181}), isNull);
      expect(jsonGeoPoint(<String, dynamic>{'lat': 21}), isNull);
      expect(jsonGeoPoint('not json'), isNull);
      expect(jsonGeoPoint(null), isNull);
    });

    // A non-finite coordinate reaching the native iOS Maps SDK crashes the
    // app; NaN also slipped past the range check (NaN > 90 is false).
    test('is null for NaN or infinite coordinates', () {
      expect(jsonGeoPoint(<String, dynamic>{'lat': 'NaN', 'lng': 41}), isNull);
      expect(
        jsonGeoPoint(<String, dynamic>{'lat': 21, 'lng': 'Infinity'}),
        isNull,
      );
      expect(jsonGeoPoint('{"lat":1e400,"lng":41}'), isNull);
    });
  });

  group('jsonLatLng', () {
    test('reads two separate values, as numbers or strings', () {
      expect(
        jsonLatLng('21.2146', 41.633),
        const GeoPoint(latitude: 21.2146, longitude: 41.633),
      );
    });

    test('accepts the range edges', () {
      expect(
        jsonLatLng(-90, 180),
        const GeoPoint(latitude: -90, longitude: 180),
      );
    });

    test('is null for a missing coordinate', () {
      expect(jsonLatLng(null, 41), isNull);
      expect(jsonLatLng(21, null), isNull);
    });

    test('is null for 0,0 — an unset pin', () {
      expect(jsonLatLng(0, 0), isNull);
      expect(jsonLatLng('0', '0.0'), isNull);
    });

    test('is null for out-of-range coordinates', () {
      expect(jsonLatLng(90.0001, 41), isNull);
      expect(jsonLatLng(21, -180.0001), isNull);
    });

    test('is null for NaN or infinite coordinates', () {
      expect(jsonLatLng(double.nan, 41), isNull);
      expect(jsonLatLng(21, double.negativeInfinity), isNull);
      expect(jsonLatLng('nan', '41'), isNull);
    });
  });
}
