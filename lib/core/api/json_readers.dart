/// Lenient readers for decoded JSON values. The backend (Laravel) may
/// serialise numbers as strings depending on the column type, so every
/// numeric read accepts both. Each returns null for anything unusable,
/// leaving the model to decide whether that's fatal.
library;

import 'dart:convert';

import '../location/geo_point.dart';
import '../utils/localized_text.dart';

/// A point sent as `{ latitude, longitude }` or `{ lat, lng }` — also
/// JSON-encoded in a string, as legacy order payloads do. Null when either
/// coordinate is missing or out of range, or for `0,0` (an unset pin, not
/// the Gulf of Guinea).
GeoPoint? jsonGeoPoint(dynamic value) {
  final dynamic json = jsonDecodedIfString(value);
  if (json is! Map) return null;
  return jsonLatLng(
    json['latitude'] ?? json['lat'],
    json['longitude'] ?? json['lng'],
  );
}

/// A point from two separate JSON values (each a number or numeric
/// string). Null when either is missing, not finite, out of range, or for
/// `0,0` (an unset pin). The one gate every server coordinate passes:
/// the native iOS Maps SDK crashes the app on an invalid one.
GeoPoint? jsonLatLng(dynamic latitude, dynamic longitude) {
  final double? lat = jsonDouble(latitude);
  final double? lng = jsonDouble(longitude);
  if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
  if (lat.abs() > 90 || lng.abs() > 180) return null;
  return GeoPoint(latitude: lat, longitude: lng);
}

/// A label sent as a plain string or as `{ "ar": "…", "en": "…" }`. Null
/// when it's missing, blank, or a map without one usable value.
LocalizedText? jsonLocalizedText(dynamic value) {
  if (jsonString(value) case final String text) {
    return LocalizedText.plain(text);
  }
  if (value is! Map) return null;
  final Map<String, String> translations = <String, String>{
    for (final MapEntry<dynamic, dynamic> entry in value.entries)
      if (jsonString(entry.value) case final String text)
        '${entry.key}'.toLowerCase(): text,
  };
  return translations.isEmpty ? null : LocalizedText.translated(translations);
}

/// The trailing number of a path like `/customer/parcels/123` or
/// `parcels/123?x=1`. Null when the path doesn't end in one.
int? jsonTrailingId(dynamic value) {
  final String? path = jsonString(value);
  if (path == null) return null;
  final String clean = path.split(RegExp(r'[?#]')).first;
  final RegExpMatch? match = RegExp(r'(\d+)/*$').firstMatch(clean);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// A nested object the backend may send JSON-encoded as a string (e.g. an
/// order line's `item_details`) — decoded; null when it's unparseable.
/// Anything that isn't a string is returned as is.
dynamic jsonDecodedIfString(dynamic value) {
  if (value is! String) return value;
  try {
    return jsonDecode(value);
  } on FormatException {
    return null;
  }
}

int? jsonInt(dynamic value) => switch (value) {
  final int v => v,
  final num v when v.isFinite => v.toInt(),
  final String v => int.tryParse(v.trim()),
  _ => null,
};

/// Null for `NaN` and infinities too — `double.tryParse` accepts "NaN"
/// and "Infinity", and no field the backend sends can mean either.
double? jsonDouble(dynamic value) {
  final double? parsed = switch (value) {
    final num v => v.toDouble(),
    final String v => double.tryParse(v.trim()),
    _ => null,
  };
  return parsed != null && parsed.isFinite ? parsed : null;
}

/// Trimmed, or null when missing, not a string, or blank.
String? jsonString(dynamic value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

/// An absolute http(s) URL, or null. Image fields may hold a bare file name
/// that only resolves against a server-side base path — useless to the app.
String? jsonHttpUrl(dynamic value) {
  final String? url = jsonString(value);
  final Uri? uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority) return null;
  return uri.isScheme('http') || uri.isScheme('https') ? url : null;
}

/// `1`, `"1"`, `true` → true; `0`, `"0"`, `false` → false; else null.
bool? jsonBool(dynamic value) => switch (value) {
  final bool v => v,
  final num v => v != 0,
  final String v => switch (v.trim().toLowerCase()) {
    '1' || 'true' => true,
    '0' || 'false' => false,
    _ => null,
  },
  _ => null,
};
