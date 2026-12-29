import 'package:dartz/dartz.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/zone/zone_repository.dart';
import 'package:ssm/features/order_tracking/data/datasources/order_tracking_remote_data_source.dart';
import 'package:ssm/features/order_tracking/data/models/order_tracking_models.dart';
import 'package:ssm/features/order_tracking/data/repos/order_tracking_repository_impl.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_status.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_tracking.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_dio_consumer.dart';

class _FakeZoneRepository implements ZoneRepository {
  @override
  Future<Either<Failure, List<int>>> ensureZoneIds() async =>
      const Right<Failure, List<int>>(<int>[1]);

  @override
  List<int> get currentZoneIds => throw UnimplementedError();

  @override
  Stream<List<int>> get zoneChanges => throw UnimplementedError();
}

void main() {
  group('OrderTrackingModels.summaryFromJson', () {
    test('reads the legacy status, amounts and store', () {
      expect(
        OrderTrackingModels.summaryFromJson(<String, dynamic>{
          'id': 100045,
          'order_status': 'pending',
          'order_amount': '57.50',
          'delivery_charge': 10,
          'store': <String, dynamic>{'name': 'Mazaq', 'phone': '+966500000000'},
        }),
        const OrderSummary(
          id: 100045,
          legacyStatus: 'pending',
          orderAmount: 57.5,
          deliveryCharge: 10,
          storeName: 'Mazaq',
          storePhone: '+966500000000',
        ),
      );
    });

    test('a "-" store phone is no phone', () {
      expect(
        OrderTrackingModels.summaryFromJson(<String, dynamic>{
          'id': 100206,
          'store': <String, dynamic>{'name': 'صيدلية عامة', 'phone': '-'},
        }).storePhone,
        isNull,
      );
    });

    test('throws ServerException without an id', () {
      expect(
        () => OrderTrackingModels.summaryFromJson(<String, dynamic>{}),
        throwsA(isA<ServerException>()),
      );
    });

    // The courier confirming the cash now marks the order paid.
    test('reads a delivered cash order as paid in cash', () {
      final OrderSummary summary =
          OrderTrackingModels.summaryFromJson(<String, dynamic>{
            'id': 100089,
            'payment_status': 'PAID',
            'payment_method': 'cash_on_delivery',
          });

      expect(summary.paymentStatus, 'paid');
      expect(summary.isPaid, isTrue);
      expect(summary.isCash, isTrue);
    });

    test('unpaid, or paid another way, is not "paid in cash"', () {
      final OrderSummary unpaid = OrderTrackingModels.summaryFromJson(
        <String, dynamic>{'id': 1, 'payment_status': 'unpaid'},
      );
      final OrderSummary card = OrderTrackingModels.summaryFromJson(
        <String, dynamic>{
          'id': 1,
          'payment_status': 'paid',
          'payment_method': 'digital_payment',
        },
      );

      expect(unpaid.isPaid, isFalse);
      expect(card.isPaid && card.isCash, isFalse);
    });
  });

  group('OrderTrackingModels.linesFromJson', () {
    test('the order itself instead of a list means no lines', () {
      expect(
        OrderTrackingModels.linesFromJson(<String, dynamic>{'id': 100206}),
        isEmpty,
      );
    });

    test('reads item_details as a map or as a JSON string', () {
      expect(
        OrderTrackingModels.linesFromJson(<dynamic>[
          <String, dynamic>{
            'quantity': 2,
            'price': '20',
            'item_details': <String, dynamic>{'name': 'Burger'},
          },
          <String, dynamic>{
            'quantity': '1',
            'price': 5.5,
            'item_details': '{"name":"Fries"}',
          },
        ]),
        const <OrderLine>[
          OrderLine(name: 'Burger', quantity: 2, unitPrice: 20),
          OrderLine(name: 'Fries', quantity: 1, unitPrice: 5.5),
        ],
      );
    });

    test('skips lines without a name, quantity or price', () {
      expect(
        OrderTrackingModels.linesFromJson(<dynamic>[
          <String, dynamic>{'quantity': 1, 'price': 1, 'item_details': '{'},
          <String, dynamic>{
            'quantity': 0,
            'price': 1,
            'item_details': <String, dynamic>{'name': 'x'},
          },
          <String, dynamic>{
            'quantity': 1,
            'item_details': <String, dynamic>{'name': 'x'},
          },
        ]),
        isEmpty,
      );
    });

    test('throws ServerException when the body is not a list', () {
      expect(
        () => OrderTrackingModels.linesFromJson(<String, dynamic>{}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('OrderTrackingModels.trackingFromJson', () {
    test('reads the canonical status, driver and location', () {
      expect(
        OrderTrackingModels.trackingFromJson(<String, dynamic>{
          'order_id': 9,
          'ssm_status': 'out_for_delivery',
          'tracking_allowed': true,
          'driver': <String, dynamic>{'id': 3, 'name': 'Omar'},
          'location': <String, dynamic>{
            'latitude': '24.7',
            'longitude': 46.6,
            'is_fresh': false,
          },
        }),
        const OrderTracking(
          orderId: 9,
          status: OrderStatus.outForDelivery,
          trackingAllowed: true,
          driverName: 'Omar',
          location: DriverLocation(
            point: GeoPoint(latitude: 24.7, longitude: 46.6),
            isFresh: false,
          ),
        ),
      );
    });

    test('drops a driver location the map could not draw', () {
      for (final Map<String, dynamic> location in <Map<String, dynamic>>[
        <String, dynamic>{'latitude': 'NaN', 'longitude': 46.6},
        <String, dynamic>{'latitude': 24.7, 'longitude': 400},
        <String, dynamic>{'latitude': 0, 'longitude': 0},
      ]) {
        final OrderTracking tracking = OrderTrackingModels.trackingFromJson(
          <String, dynamic>{'order_id': 9, 'location': location},
        );

        expect(tracking.location, isNull, reason: '$location');
      }
    });

    test('a null ssm_status (merchant not acted yet) stays null', () {
      final OrderTracking tracking =
          OrderTrackingModels.trackingFromJson(<String, dynamic>{
            'order_id': 9,
            'ssm_status': null,
            'tracking_allowed': false,
            'driver': null,
            'location': null,
          });

      expect(tracking.status, isNull);
      expect(tracking.driverName, isNull);
      expect(tracking.location, isNull);
    });

    test('knows every canonical status', () {
      const Map<String, OrderStatus> wire = <String, OrderStatus>{
        'pending_merchant': OrderStatus.pendingMerchant,
        'accepted': OrderStatus.accepted,
        'preparing': OrderStatus.preparing,
        'ready_for_pickup': OrderStatus.readyForPickup,
        'dispatching': OrderStatus.dispatching,
        'driver_assigned': OrderStatus.driverAssigned,
        'driver_accepted': OrderStatus.driverAccepted,
        'picked_up': OrderStatus.pickedUp,
        'out_for_delivery': OrderStatus.outForDelivery,
        'delivered': OrderStatus.delivered,
        'rejected': OrderStatus.rejected,
        'cancelled': OrderStatus.cancelled,
        'assignment_failed': OrderStatus.assignmentFailed,
      };
      for (final MapEntry<String, OrderStatus> e in wire.entries) {
        expect(OrderTrackingModels.statusFromWire(e.key), e.value);
      }
      expect(wire.values.toSet(), OrderStatus.values.toSet());
      expect(OrderTrackingModels.statusFromWire('teleported'), isNull);
    });

    test('failed and refunded orders read as cancelled, not pending', () {
      for (final String wire in <String>['failed', 'refunded', 'canceled']) {
        expect(
          OrderTrackingModels.statusFromWire(wire),
          OrderStatus.cancelled,
          reason: wire,
        );
      }
    });
  });

  group('OrderTrackingModels.deliveryOtpFromJson', () {
    test('reads the code and its expiry', () {
      expect(
        OrderTrackingModels.deliveryOtpFromJson(<String, dynamic>{
          'delivery_otp': <String, dynamic>{
            'challenge_id': 'c1',
            'otp': '048213',
            'expires_at': '2026-09-26T12:30:00Z',
          },
        }),
        DeliveryOtp(
          code: '048213',
          expiresAt: DateTime.utc(2026, 9, 26, 12, 30),
        ),
      );
    });

    test('a numeric code keeps its leading zeros', () {
      expect(
        OrderTrackingModels.deliveryOtpFromJson(<String, dynamic>{
          'delivery_otp': <String, dynamic>{'otp': 48213},
        }).code,
        '048213',
      );
    });

    test('throws ServerException without a code', () {
      expect(
        () => OrderTrackingModels.deliveryOtpFromJson(<String, dynamic>{
          'delivery_otp': <String, dynamic>{},
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('OrderTrackingRepositoryImpl', () {
    late FakeDioConsumer consumer;
    late OrderTrackingRepositoryImpl repository;

    setUp(() {
      consumer = FakeDioConsumer();
      repository = OrderTrackingRepositoryImpl(
        remote: OrderTrackingRemoteDataSourceImpl(consumer: consumer),
        zoneRepository: _FakeZoneRepository(),
      );
    });

    test('the legacy endpoints take the id as order_id', () async {
      consumer.response = <String, dynamic>{'id': 9};
      await repository.getSummary(9);
      expect(consumer.lastPath, ApiEndpoints.orderTrack);
      expect(consumer.lastQuery, <String, dynamic>{'order_id': 9});

      consumer.response = <dynamic>[];
      await repository.getLines(9);
      expect(consumer.lastPath, ApiEndpoints.orderDetails);
      expect(consumer.lastQuery, <String, dynamic>{'order_id': 9});
    });

    test('tracking and the OTP take the id in the path', () async {
      consumer.response = <String, dynamic>{'order_id': 9};
      await repository.getTracking(9);
      expect(consumer.lastPath, '/api/v1/customer/orders/9/tracking');

      consumer.response = <String, dynamic>{
        'delivery_otp': <String, dynamic>{'otp': '123456'},
      };
      await repository.requestDeliveryOtp(9);
      expect(consumer.lastVerb, 'POST');
      expect(
        consumer.lastPath,
        '/api/v1/customer/orders/9/delivery-otp/request',
      );
    });

    test('an OTP before out-for-delivery is a ConflictFailure', () async {
      consumer.error = const ConflictException(
        message: 'Not available',
        code: 'otp-not-available',
      );

      expect(
        await repository.requestDeliveryOtp(9),
        const Left<Failure, DeliveryOtp>(
          ConflictFailure(message: 'Not available', code: 'otp-not-available'),
        ),
      );
    });

    test('a cancel PUTs the order id and reason', () async {
      consumer.response = <String, dynamic>{'message': 'Order canceled'};

      final Either<Failure, Unit> result = await repository.cancelOrder(
        9,
        reason: 'Changed my mind',
      );

      expect(result, const Right<Failure, Unit>(unit));
      expect(consumer.lastVerb, 'PUT');
      expect(consumer.lastPath, ApiEndpoints.orderCancel);
      expect(consumer.lastBody, <String, dynamic>{
        'order_id': 9,
        'reason': 'Changed my mind',
      });
    });

    test(
      'a cancel after the merchant accepted is a ForbiddenFailure',
      () async {
        consumer.error = const ForbiddenException(message: 'Not allowed');

        expect(
          await repository.cancelOrder(9, reason: 'Too slow'),
          const Left<Failure, Unit>(ForbiddenFailure(message: 'Not allowed')),
        );
      },
    );

    test(
      'a refusal sent with a success status is a ForbiddenFailure',
      () async {
        consumer.response = <String, dynamic>{
          'errors': <dynamic>[
            <String, dynamic>{'code': 'order', 'message': 'Not allowed'},
          ],
        };

        expect(
          await repository.cancelOrder(9, reason: 'Too slow'),
          const Left<Failure, Unit>(
            ForbiddenFailure(message: 'Not allowed', code: 'order'),
          ),
        );
      },
    );
  });
}
