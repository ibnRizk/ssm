import '../location/geo_point.dart';

/// Decodes Google's [encoded polyline](https://developers.google.com/maps/documentation/utilities/polylinealgorithm)
/// format (precision 5) — what the Routes and Directions APIs send a route
/// as.
///
/// Throws [FormatException] for a truncated or corrupt string rather than
/// returning half a route.
List<GeoPoint> decodePolyline(String encoded) {
  final List<GeoPoint> points = <GeoPoint>[];
  int index = 0;
  int lat = 0;
  int lng = 0;

  int nextDelta() {
    int shift = 0;
    int result = 0;
    int byte;
    do {
      if (index >= encoded.length) {
        throw const FormatException('Truncated polyline');
      }
      byte = encoded.codeUnitAt(index++) - 63;
      // Characters `?` (63) to `~` (126) carry 6 bits each.
      if (byte < 0 || byte > 0x3f) {
        throw const FormatException('Invalid polyline character');
      }
      result |= (byte & 0x1f) << shift;
      shift += 5;
      // A 32-bit delta never needs more than 7 chunks.
      if (shift > 35) throw const FormatException('Polyline value too long');
    } while (byte >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += nextDelta();
    lng += nextDelta();
    final double latitude = lat / 1e5;
    final double longitude = lng / 1e5;
    if (latitude.abs() > 90 || longitude.abs() > 180) {
      throw const FormatException('Polyline point out of range');
    }
    points.add(GeoPoint(latitude: latitude, longitude: longitude));
  }
  return points;
}
