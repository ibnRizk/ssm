import 'dart:async';

import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/zone/delivery_location_repository.dart';
import '../../domain/entities/address.dart';
import '../../domain/repos/address_repository.dart';
import '../datasources/address_remote_data_source.dart';
import '../models/requests/add_address_request.dart';

class AddressRepositoryImpl implements AddressRepository {
  final AddressRemoteDataSource remote;

  /// Re-resolved after the addresses change: a deleted address may be the
  /// one being browsed, and a new one may be the fallback when the device
  /// can't tell where it is.
  final DeliveryLocationRepository deliveryLocation;

  const AddressRepositoryImpl({
    required this.remote,
    required this.deliveryLocation,
  });

  @override
  Future<Either<Failure, List<Address>>> getAddresses() =>
      safeApiCall(remote.getAddresses);

  @override
  Future<Either<Failure, Unit>> addAddress(NewAddress address) =>
      _thenRefresh(
        safeApiCall(() async {
          await remote.addAddress(AddAddressRequest(address));
          return unit;
        }),
      );

  @override
  Future<Either<Failure, Unit>> deleteAddress(int id) => _thenRefresh(
    safeApiCall(() async {
      await remote.deleteAddress(id);
      return unit;
    }),
  );

  /// The refresh runs in the background — the change itself is done, and
  /// screens follow the zone through its change stream.
  Future<Either<Failure, Unit>> _thenRefresh(
    Future<Either<Failure, Unit>> change,
  ) async {
    final Either<Failure, Unit> result = await change;
    if (result.isRight()) unawaited(deliveryLocation.refresh());
    return result;
  }
}
