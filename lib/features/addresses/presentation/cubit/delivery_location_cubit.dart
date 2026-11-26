import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/location/delivery_location.dart';
import '../../../../core/session/session_repository.dart';
import '../../../../core/zone/delivery_location_repository.dart';
import '../../domain/entities/address.dart';
import '../../domain/repos/address_repository.dart';
import 'delivery_location_state.dart';

/// App-wide (a lazy singleton provided above the router): the location the
/// catalog is browsed from, behind the Home location selector.
class DeliveryLocationCubit extends Cubit<DeliveryLocationState> {
  final DeliveryLocationRepository repository;
  final AddressRepository addressRepository;
  final SessionRepository sessionRepository;

  /// The clock behind [appResumed]'s throttle; injectable for tests.
  final DateTime Function() _now;

  late final StreamSubscription<ActiveDeliveryLocation> _changes;

  DeliveryLocationCubit({
    required this.repository,
    required this.addressRepository,
    required this.sessionRepository,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(DeliveryLocationState(active: repository.activeLocation)) {
    _changes = repository.activeLocationChanges.listen((
      ActiveDeliveryLocation active,
    ) {
      emit(state.copyWith(active: active));
      // A chosen or fallback address needs its label.
      if (active.addressId != null && state.activeAddress == null) {
        loadAddresses();
      }
    });
  }

  /// A resume re-reads the live location at most this often — a GPS fix
  /// costs battery, and the customer rarely changes city between two.
  static const Duration resumeRefreshInterval = Duration(minutes: 2);

  DateTime? _lastResumeRefresh;

  /// The customer was sent to the settings to turn location on; their
  /// return is worth a fresh look whatever the throttle says.
  bool _awaitingSettings = false;

  /// The saved addresses for the selector sheet. A guest has none — no
  /// request. A failure keeps the list already shown.
  Future<void> loadAddresses() async {
    if (!await sessionRepository.isSignedIn()) {
      if (!isClosed) emit(state.copyWith(addresses: const <Address>[]));
      return;
    }
    final Either<Failure, List<Address>> result = await addressRepository
        .getAddresses();
    if (isClosed) return;
    result.fold(
      (_) {},
      (List<Address> addresses) => emit(state.copyWith(addresses: addresses)),
    );
  }

  Future<void> useCurrentLocation() => _switch(repository.useCurrentLocation);

  Future<void> useAddress(int addressId) =>
      _switch(() => repository.useAddress(addressId));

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
  /// location on. Only re-read when that can't prompt for permission again
  /// — after a plain "denied", a resume would ask every time.
  Future<void> appResumed() async {
    final DateTime now = _now();
    final bool fromSettings = _awaitingSettings;
    final DateTime? last = _lastResumeRefresh;
    final bool due =
        last == null || now.difference(last) >= resumeRefreshInterval;
    final bool followsLocation = switch (state.active) {
      LiveDeliveryLocation() => true,
      FallbackAddressLocation(:final LocationFailureReason reason) =>
        reason != LocationFailureReason.permissionDenied,
      // Nothing resolved (Home shows why): location may be fixed now. The
      // refresh never prompts, so it's safe to try.
      null => true,
      ChosenAddressLocation() => false,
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
