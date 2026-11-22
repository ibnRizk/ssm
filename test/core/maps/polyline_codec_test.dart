import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/polyline_codec.dart';

void main() {
  test('decodes the reference polyline from Google\'s documentation', () {
    expect(decodePolyline(r'_p~iF~ps|U_ulLnnqC_mqNvxq`@'), const <GeoPoint>[
      GeoPoint(latitude: 38.5, longitude: -120.2),
      GeoPoint(latitude: 40.7, longitude: -120.95),
      GeoPoint(latitude: 43.252, longitude: -126.453),
    ]);
  });

  test('an empty string is an empty line', () {
    expect(decodePolyline(''), isEmpty);
  });

  test('a truncated string throws instead of returning half a route', () {
    // The reference string cut in the middle of a value.
    expect(() => decodePolyline('_p~iF~ps|U_ulL'), throwsFormatException);
  });

  test('a character outside the encoding throws', () {
    expect(() => decodePolyline('_p~iF ps|U'), throwsFormatException);
  });
}
