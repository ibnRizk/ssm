import 'package:equatable/equatable.dart';

import '../error/failures.dart';

/// What the catalog is scoped to right now — the outcome of resolving the
/// delivery zone. The live location wins unless the customer picked one of
/// their saved addresses; a saved address only stands in for the location
/// when the device can't tell where it is.
sealed class ActiveDeliveryLocation extends Equatable {
  const ActiveDeliveryLocation();

  /// The saved address whose zone is in use; null for the live location.
  int? get addressId => null;

  @override
  List<Object?> get props => [];
}

/// The zone at the device's live location.
final class LiveDeliveryLocation extends ActiveDeliveryLocation {
  const LiveDeliveryLocation();
}

/// A saved address the customer picked in the location selector.
final class ChosenAddressLocation extends ActiveDeliveryLocation {
  @override
  final int addressId;

  const ChosenAddressLocation(this.addressId);

  @override
  List<Object?> get props => [addressId];
}

/// The customer's most recent address, used because the live location
/// couldn't be read — [reason] says why, so the UI can offer the fix.
final class FallbackAddressLocation extends ActiveDeliveryLocation {
  @override
  final int addressId;
  final LocationFailureReason reason;

  const FallbackAddressLocation(this.addressId, this.reason);

  @override
  List<Object?> get props => [addressId, reason];
}

/// One saved address's delivery zone.
typedef AddressZone = ({int addressId, int zoneId});
