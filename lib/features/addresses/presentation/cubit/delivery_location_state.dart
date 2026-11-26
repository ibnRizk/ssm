import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/location/delivery_location.dart';
import '../../domain/entities/address.dart';

/// What the Home location selector shows, and offers in its sheet.
final class DeliveryLocationState extends Equatable {
  /// Null until the zone is first resolved.
  final ActiveDeliveryLocation? active;

  /// The saved addresses to pick from; empty for a guest.
  final List<Address> addresses;

  /// A switch is resolving — the selector shows progress.
  final bool switching;

  /// Why the last switch failed; the previous location stays in use.
  final Failure? failure;

  const DeliveryLocationState({
    this.active,
    this.addresses = const <Address>[],
    this.switching = false,
    this.failure,
  });

  /// The saved address being browsed; null for the live location, or when
  /// the address list hasn't been loaded yet.
  Address? get activeAddress {
    final int? id = active?.addressId;
    if (id == null) return null;
    for (final Address a in addresses) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// [failure] is dropped unless passed again: it's reported once.
  DeliveryLocationState copyWith({
    ActiveDeliveryLocation? active,
    List<Address>? addresses,
    bool? switching,
    Failure? failure,
  }) => DeliveryLocationState(
    active: active ?? this.active,
    addresses: addresses ?? this.addresses,
    switching: switching ?? this.switching,
    failure: failure,
  );

  @override
  List<Object?> get props => [active, addresses, switching, failure];
}
