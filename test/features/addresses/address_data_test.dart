import 'package:dartz/dartz.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/addresses/data/datasources/address_remote_data_source.dart';
import 'package:ssm/core/location/device_location_data_source.dart';
import 'package:ssm/features/addresses/data/models/address_model.dart';
import 'package:ssm/features/addresses/data/repos/address_repository_impl.dart';
import 'package:ssm/core/location/location_repository_impl.dart';
import 'package:ssm/features/addresses/domain/entities/address.dart';
import 'package:ssm/features/addresses/domain/repos/address_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_delivery_location_repository.dart';
import '../../helpers/fake_dio_consumer.dart';

const NewAddress _newAddress = NewAddress(
  type: AddressType.home,
  contactPersonName: 'Sara Customer',
  contactPersonNumber: '+966512345678',
  address: 'Olaya St 12, Riyadh',
  location: GeoPoint(latitude: 24.71, longitude: 46.68),
);

class _FakeDevice implements DeviceLocationDataSource {
  Object? error;

  @override
  Future<GeoPoint> getCurrentLocation({
    bool askToEnableService = false,
    bool requestPermission = true,
    bool coarse = false,
  }) async {
    if (error case final Object e) throw e;
    return const GeoPoint(latitude: 1, longitude: 2);
  }

  @override
  bool get canAskToEnableService => false;

  @override
  Future<bool> openSettingsFor(LocationFailureReason reason) async => true;
}

void main() {
  group('AddressModel.listFromJson', () {
    test('reads the addresses envelope, coordinates as strings', () {
      final List<AddressModel> addresses = AddressModel.listFromJson(
        <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{
              'id': 12,
              'user_id': 7,
              'address_type': 'home',
              'contact_person_name': 'Sara Customer',
              'contact_person_number': '+966512345678',
              'address': 'Olaya St 12, Riyadh',
              'latitude': '24.7100',
              'longitude': '46.6800',
            },
          ],
        },
      );

      expect(
        addresses.single.props,
        const Address(
          id: 12,
          type: AddressType.home,
          contactPersonName: 'Sara Customer',
          contactPersonNumber: '+966512345678',
          address: 'Olaya St 12, Riyadh',
          location: GeoPoint(latitude: 24.71, longitude: 46.68),
        ).props,
      );
    });

    test('skips entries without an id or address text', () {
      final List<AddressModel> addresses = AddressModel.listFromJson(
        <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{'address': 'No id'},
            <String, dynamic>{'id': 3},
            <String, dynamic>{'id': '4', 'address': 'Kept'},
          ],
        },
      );

      expect(addresses.map((Address a) => a.id), <int>[4]);
    });

    test('keeps an entry with unusable coordinates, without a location', () {
      final List<AddressModel> addresses = AddressModel.listFromJson(
        <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{'id': 1, 'address': 'x', 'latitude': 'n/a'},
          ],
        },
      );

      expect(addresses.single.location, isNull);
    });

    test('drops out-of-range, non-finite or unset coordinates', () {
      final List<AddressModel> addresses = AddressModel.listFromJson(
        <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{
              'id': 1,
              'address': 'x',
              'latitude': '95',
              'longitude': '46',
            },
            <String, dynamic>{
              'id': 2,
              'address': 'y',
              'latitude': 'Infinity',
              'longitude': '46',
            },
            <String, dynamic>{
              'id': 3,
              'address': 'z',
              'latitude': 0,
              'longitude': 0,
            },
          ],
        },
      );

      expect(
        addresses.map((AddressModel a) => a.location),
        everyElement(isNull),
      );
    });

    test('reads the zone the server resolved for the address', () {
      final List<AddressModel> addresses = AddressModel.listFromJson(
        <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{'id': 1, 'address': 'x', 'zone_id': '2'},
            <String, dynamic>{'id': 2, 'address': 'y'},
          ],
        },
      );

      expect(addresses.map((Address a) => a.zoneId), <int?>[2, null]);
    });

    test('reads unknown address types as other', () {
      expect(AddressModel.addressTypeFromWire('others'), AddressType.other);
      expect(AddressModel.addressTypeFromWire('OFFICE'), AddressType.office);
      expect(AddressModel.addressTypeFromWire(null), AddressType.other);
    });

    test('throws ServerException without an addresses list', () {
      expect(
        () => AddressModel.listFromJson(<String, dynamic>{'data': <dynamic>[]}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('AddressRemoteDataSource', () {
    test('add posts every field the API requires', () async {
      final FakeDioConsumer consumer = FakeDioConsumer();

      await AddressRepositoryImpl(
        remote: AddressRemoteDataSourceImpl(consumer: consumer),
        deliveryLocation: FakeDeliveryLocationRepository(),
      ).addAddress(_newAddress);

      expect(consumer.lastPath, ApiEndpoints.addressAdd);
      expect(consumer.lastBody, <String, dynamic>{
        'address_type': 'home',
        'contact_person_name': 'Sara Customer',
        'contact_person_number': '+966512345678',
        'address': 'Olaya St 12, Riyadh',
        'latitude': '24.7100000',
        'longitude': '46.6800000',
      });
    });

    test('delete sends the id as the address_id query parameter', () async {
      final FakeDioConsumer consumer = FakeDioConsumer();

      await AddressRemoteDataSourceImpl(consumer: consumer).deleteAddress(12);

      expect(consumer.lastVerb, 'DELETE');
      expect(consumer.lastPath, ApiEndpoints.addressDelete);
      expect(consumer.lastQuery, <String, dynamic>{'address_id': 12});
    });
  });

  group('AddressRepositoryImpl re-resolves the delivery location', () {
    late FakeDioConsumer consumer;
    late FakeDeliveryLocationRepository location;
    late AddressRepositoryImpl repository;

    setUp(() {
      consumer = FakeDioConsumer();
      location = FakeDeliveryLocationRepository();
      repository = AddressRepositoryImpl(
        remote: AddressRemoteDataSourceImpl(consumer: consumer),
        deliveryLocation: location,
      );
    });

    test('after an address is added', () async {
      await repository.addAddress(_newAddress);

      expect(location.refreshCalls, 1);
    });

    test('after an address is deleted', () async {
      await repository.deleteAddress(12);

      expect(location.refreshCalls, 1);
    });

    test('not when the change failed', () async {
      consumer.error = const InternetConnectionException(message: 'offline');

      await repository.deleteAddress(12);

      expect(location.refreshCalls, 0);
    });
  });

  group('repositories', () {
    test('an out-of-coverage 403 keeps its coordinates code', () async {
      final FakeDioConsumer consumer = FakeDioConsumer()
        ..error = const ForbiddenException(
          message: 'Out of coverage!',
          code: outOfCoverageCode,
        );

      final Either<Failure, Unit> result = await AddressRepositoryImpl(
        remote: AddressRemoteDataSourceImpl(consumer: consumer),
        deliveryLocation: FakeDeliveryLocationRepository(),
      ).addAddress(_newAddress);

      expect(
        result,
        const Left<Failure, Unit>(
          ForbiddenFailure(
            message: 'Out of coverage!',
            code: outOfCoverageCode,
          ),
        ),
      );
    });

    test('a denied location permission maps to LocationFailure', () async {
      final _FakeDevice device = _FakeDevice()
        ..error = const LocationException(
          reason: LocationFailureReason.permissionDenied,
        );

      final Either<Failure, GeoPoint> result = await LocationRepositoryImpl(
        device: device,
      ).getCurrentLocation();

      expect(
        result,
        const Left<Failure, GeoPoint>(
          LocationFailure(reason: LocationFailureReason.permissionDenied),
        ),
      );
    });
  });
}
