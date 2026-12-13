import 'package:equatable/equatable.dart';

import '../error/failures.dart';
import 'delivery_location.dart';

/// What the Home location selector shows.
final class DeliveryLocationState extends Equatable {
  /// Null until the zone is first resolved.
  final ActiveDeliveryLocation? active;

  /// A switch is resolving — the selector shows progress.
  final bool switching;

  /// Why the last switch failed; the previous location stays in use.
  final Failure? failure;

  const DeliveryLocationState({
    this.active,
    this.switching = false,
    this.failure,
  });

  /// [failure] is dropped unless passed again: it's reported once.
  DeliveryLocationState copyWith({
    ActiveDeliveryLocation? active,
    bool? switching,
    Failure? failure,
  }) => DeliveryLocationState(
    active: active ?? this.active,
    switching: switching ?? this.switching,
    failure: failure,
  );

  @override
  List<Object?> get props => [active, switching, failure];
}
