import 'package:equatable/equatable.dart';

import '../error/failures.dart';
import 'delivery_point.dart';

/// Where a one-time delivery location stands on a screen that needs one
/// (checkout, a pharmacy request): read from the GPS or dropped on the map,
/// then checked by the server for the store.
sealed class DeliveryPointStatus extends Equatable {
  const DeliveryPointStatus();

  /// The checked point; null while locating or after a failure.
  DeliveryPoint? get point => null;

  /// Where it's delivered, checked for a store or not; null while there's
  /// no usable location.
  DeliverySpot? get spot => point;

  @override
  List<Object?> get props => [];
}

/// Nothing asked for yet — e.g. no store chosen to check against.
final class DeliveryPointNone extends DeliveryPointStatus {
  const DeliveryPointNone();
}

/// Reading the GPS, or checking a location with the server.
final class DeliveryPointLocating extends DeliveryPointStatus {
  const DeliveryPointLocating();
}

final class DeliveryPointReady extends DeliveryPointStatus {
  @override
  final DeliveryPoint point;
  final DeliveryPointSource source;

  @override
  DeliverySpot get spot => point;

  const DeliveryPointReady(this.point, this.source);

  @override
  List<Object?> get props => [point, source];
}

/// Located without a store to check it against — the server decides on
/// coverage and price when the request is sent.
final class DeliverySpotReady extends DeliveryPointStatus {
  @override
  final DeliverySpot spot;
  final DeliveryPointSource source;

  const DeliverySpotReady(this.spot, this.source);

  @override
  List<Object?> get props => [spot, source];
}

/// No usable location: the GPS couldn't be read (a [LocationFailure]), the
/// spot is outside the store's zone ([outOfZone]), or the check failed.
/// The customer can retry or pick on the map.
final class DeliveryPointFailed extends DeliveryPointStatus {
  final Failure failure;

  const DeliveryPointFailed(this.failure);

  bool get outOfZone => switch (failure) {
    ServerFailure(:final String? code) ||
    ForbiddenFailure(:final String? code) => code == deliveryOutOfZoneCode,
    _ => false,
  };

  @override
  List<Object?> get props => [failure];
}

/// Who receives a delivery when it isn't the signed-in customer.
class DeliveryRecipient extends Equatable {
  final String name;

  /// E.164, e.g. `+966512345678`.
  final String phone;

  const DeliveryRecipient({required this.name, required this.phone});

  @override
  List<Object?> get props => [name, phone];
}
