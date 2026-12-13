import 'package:equatable/equatable.dart';

import '../location/geo_point.dart';

/// One row of the place search — `/config/place-api-autocomplete`.
class PlaceSuggestion extends Equatable {
  /// What `/config/place-api-details` takes as `placeid`.
  final String placeId;

  /// The place's name, e.g. "Turbah Mall".
  final String title;

  /// Where it is, e.g. "Turbah, Saudi Arabia"; null when Google sent only
  /// one line.
  final String? subtitle;

  /// Where it is, when the search already said (`/config/map-search`) —
  /// then picking it needs no details lookup.
  final GeoPoint? point;

  const PlaceSuggestion({
    required this.placeId,
    required this.title,
    this.subtitle,
    this.point,
  });

  /// Both lines, for when only one string fits.
  String get description => subtitle == null ? title : '$title, $subtitle';

  @override
  List<Object?> get props => [placeId, title, subtitle, point];
}

/// A point with its address in words, when one is known — a picked search
/// result, or a pin the customer placed and the server reverse-geocoded.
class ResolvedPlace extends Equatable {
  final GeoPoint point;

  /// Null when the address couldn't be looked up — the pin still counts.
  final String? address;

  const ResolvedPlace({required this.point, this.address});

  @override
  List<Object?> get props => [point, address];
}
