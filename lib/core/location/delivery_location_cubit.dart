import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/failures.dart';
import '../zone/delivery_location_repository.dart';
import 'delivery_location.dart';
import 'delivery_location_state.dart';
import 'geo_point.dart';

/// App-wide (a lazy singleton provided above the router): the location the
/// catalog is browsed from, behind the Home location selector — the live
/// location, or a spot picked on the map (guests included).
class DeliveryLocationCubit extends Cubit<DeliveryLocationState> {
  final DeliveryLocationRepository repository;

  /// The clock behind [appResumed]'s throttle; injectable for tests.
  final DateTime Function() _now;

  late final StreamSubscription<ActiveDeliveryLocation> _changes;

  DeliveryLocationCubit({
    required this.repository,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(DeliveryLocationState(active: repository.activeLocation)) {
    _changes = repository.activeLocationChanges.listen(
      (ActiveDeliveryLocation active) => emit(state.copyWith(active: active)),
    );
  }

  /// A resume re-reads the live location at most this often — a GPS fix
  /// costs battery, and the customer rarely changes city between two.
  static const Duration resumeRefreshInterval = Duration(minutes: 2);

  DateTime? _lastResumeRefresh;

  /// The customer was sent to the settings to turn location on; their
  /// return is worth a fresh look whatever the throttle says.
  bool _awaitingSettings = false;

  Future<void> useCurrentLocation() => _switch(repository.useCurrentLocation);

  /// Browse from a spot picked on the map.
  Future<void> usePin(GeoPoint point, {String? label}) =>
      _switch(() => repository.usePin(point, label: label));

  /// Location services are off and the customer wants them on: the in-app
  /// prompt where there is one, else the settings — then the next
  /// [appResumed] re-reads the location.
  Future<void> turnOnLocation() async {
    if (state.switching) return;
    emit(state.copyWith(switching: true));
    final Either<Failure, ActiveDeliveryLocation>? result = await repository
        .turnOnLocation();
    if (isClosed) return;
    if (result == null) {
      _awaitingSettings = true;
      emit(state.copyWith(switching: false));
      return;
    }
    _emitSwitched(result);
  }

  /// Back in the foreground: the customer may have moved, or turned
  /// location on. A picked pin doesn't move, so it isn't re-read. The
  /// refresh never prompts, so it's safe after a plain "denied" too.
  Future<void> appResumed() async {
    final DateTime now = _now();
    final bool fromSettings = _awaitingSettings;
    final DateTime? last = _lastResumeRefresh;
    final bool due =
        last == null || now.difference(last) >= resumeRefreshInterval;
    final bool followsLocation = switch (state.active) {
      LiveDeliveryLocation() || null => true,
      PinnedDeliveryLocation() => false,
    };
    if (!fromSettings && !(followsLocation && due)) return;
    _awaitingSettings = false;
    _lastResumeRefresh = now;
    // A failure leaves the zone as it was; screens report their own.
    await repository.refresh();
  }

  Future<void> _switch(
    Future<Either<Failure, ActiveDeliveryLocation>> Function() run,
  ) async {
    if (state.switching) return;
    emit(state.copyWith(switching: true));
    final Either<Failure, ActiveDeliveryLocation> result = await run();
    if (isClosed) return;
    _emitSwitched(result);
  }

  void _emitSwitched(Either<Failure, ActiveDeliveryLocation> result) {
    result.fold(
      (Failure failure) =>
          emit(state.copyWith(switching: false, failure: failure)),
      (ActiveDeliveryLocation active) =>
          emit(state.copyWith(active: active, switching: false)),
    );
  }

  @override
  Future<void> close() async {
    await _changes.cancel();
    return super.close();
  }
}
