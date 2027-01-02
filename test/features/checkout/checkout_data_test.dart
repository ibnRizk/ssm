import 'package:dartz/dartz.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/zone/zone_repository.dart';
import 'package:ssm/features/checkout/data/datasources/checkout_remote_data_source.dart';
import 'package:ssm/features/checkout/data/models/order_quote_model.dart';
import 'package:ssm/features/checkout/data/models/placed_order_model.dart';
import 'package:ssm/features/checkout/data/models/requests/place_order_body.dart';
import 'package:ssm/features/checkout/data/models/requests/quote_order_body.dart';
import 'package:ssm/features/checkout/data/repos/checkout_repository_impl.dart';
import 'package:ssm/features/checkout/domain/entities/order_quote.dart';
import 'package:ssm/features/checkout/domain/entities/order_request.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_dio_consumer.dart';

class _FakeZoneRepository implements ZoneRepository {
  Either<Failure, List<int>> answer = const Right<Failure, List<int>>(<int>[1]);
  int calls = 0;

  @override
  Future<Either<Failure, List<int>>> ensureZoneIds() async {
    calls++;
    return answer;
  }

  @override
  List<int> get currentZoneIds => throw UnimplementedError();

  @override
  Stream<List<int>> get zoneChanges => throw UnimplementedError();
}

const OrderRequest _request = OrderRequest(
  storeId: 7,
  orderAmount: 42.5,
  distanceKm: 3.14159,
  deliveryAddress: 'Olaya St 12, Riyadh',
  location: GeoPoint(latitude: 24.71, longitude: 46.68),
  contactPersonName: 'Sara Customer',
  contactPersonNumber: '+966512345678',
  zoneId: 2,
);

const String _key = '3b241101-e2bb-4255-8caf-4136c566a962';

/// The production quote shape (Postman "Quote contract").
Map<String, dynamic> _quoteBody({bool freeDelivery = false, String? source}) =>
    <String, dynamic>{
      'subtotal': 40,
      'tax': 6.05,
      'discounts': <String, dynamic>{'coupon': 2.5, 'delivery': 0},
      'original_delivery_charge': 7,
      'delivery_charge': freeDelivery ? 0 : 7,
      'free_delivery_applied': freeDelivery,
      'free_delivery_source': source,
      'total': 50.55,
      'currency': 'SAR',
    };

Map<String, dynamic> _refusal(String code, String message) => <String, dynamic>{
  'errors': <Map<String, String>>[
    <String, String>{'code': code, 'message': message},
  ],
};

void main() {
  group('PlaceOrderBody', () {
    test('is a cash-on-delivery current-location delivery order', () {
      expect(const PlaceOrderBody(_request).toJson(), <String, dynamic>{
        'order_type': 'delivery',
        'payment_method': 'cash_on_delivery',
        'store_id': 7,
        'order_amount': 42.5,
        'distance': 3.142,
        'address': 'Olaya St 12, Riyadh',
        'latitude': '24.71',
        'longitude': '46.68',
        'address_type': 'current_location',
        'contact_person_name': 'Sara Customer',
        'contact_person_number': '+966512345678',
      });
    });

    test('an online order is "digital_payment"', () {
      const OrderRequest online = OrderRequest(
        storeId: 7,
        orderAmount: 42.5,
        distanceKm: 3,
        deliveryAddress: 'Olaya St 12, Riyadh',
        location: GeoPoint(latitude: 24.71, longitude: 46.68),
        paymentMethod: OrderPaymentMethod.online,
      );

      expect(
        const PlaceOrderBody(online).toJson()['payment_method'],
        'digital_payment',
      );
    });

    test('omits contact keys when both are null', () {
      const OrderRequest noContact = OrderRequest(
        storeId: 7,
        orderAmount: 42.5,
        distanceKm: 3.14159,
        deliveryAddress: 'Olaya St 12, Riyadh',
        location: GeoPoint(latitude: 24.71, longitude: 46.68),
      );

      final Map<String, dynamic> body = const PlaceOrderBody(noContact).toJson();

      expect(body, isNot(contains('contact_person_name')));
      expect(body, isNot(contains('contact_person_number')));
      expect(body, containsPair('address_type', 'current_location'));
    });
  });

  group('QuoteOrderBody', () {
    test('is a delivery quote for the store at the distance, in km', () {
      expect(
        const QuoteOrderBody(
          QuoteRequest(storeId: 7, distanceKm: 3.14159),
        ).toJson(),
        <String, dynamic>{
          'store_id': 7,
          'order_type': 'delivery',
          'distance': 3.142,
        },
      );
    });
  });

  group('OrderQuoteModel.fromJson', () {
    test('reads the breakdown', () {
      expect(
        OrderQuoteModel.fromJson(_quoteBody()),
        const OrderQuoteModel(
          subtotal: 40,
          tax: 6.05,
          couponDiscount: 2.5,
          originalDeliveryCharge: 7,
          deliveryCharge: 7,
          total: 50.55,
          currency: 'SAR',
        ),
      );
    });

    test('reads why delivery is free', () {
      final OrderQuoteModel quote = OrderQuoteModel.fromJson(
        _quoteBody(freeDelivery: true, source: 'loyalty'),
      );

      expect(quote.freeDelivery, isTrue);
      expect(quote.freeDeliverySource, FreeDeliverySource.loyalty);
      expect(quote.deliveryCharge, 0);
      expect(quote.originalDeliveryCharge, 7);
    });

    test('free delivery with an unknown reason is still free', () {
      final OrderQuoteModel quote = OrderQuoteModel.fromJson(
        _quoteBody(freeDelivery: true, source: 'promo'),
      );

      expect(quote.freeDelivery, isTrue);
      expect(quote.freeDeliverySource, isNull);
    });

    test('throws without a total — a partial quote is never shown', () {
      expect(
        () => OrderQuoteModel.fromJson(_quoteBody()..remove('total')),
        throwsA(isA<ServerException>()),
      );
    });

    test('reads productDiscount and firstOrderDiscount from discounts map', () {
      final Map<String, dynamic> body = <String, dynamic>{
        ..._quoteBody(),
        'discounts': <String, dynamic>{
          'coupon': 2.5,
          'delivery': 0,
          'product': 5.0,
          'first_order': 3.0,
        },
      };

      final OrderQuoteModel quote = OrderQuoteModel.fromJson(body);

      expect(quote.productDiscount, 5.0);
      expect(quote.firstOrderDiscount, 3.0);
    });

    test('reads minimumOrder and belowMinimumOrder; canBePlaced is false', () {
      final Map<String, dynamic> body = <String, dynamic>{
        ..._quoteBody(),
        'minimum_order': 50.0,
        'below_minimum_order': true,
      };

      final OrderQuoteModel quote = OrderQuoteModel.fromJson(body);

      expect(quote.minimumOrder, 50.0);
      expect(quote.belowMinimumOrder, isTrue);
      expect(quote.canBePlaced, isFalse);
    });

    test('reads unavailableCartIds; canBePlaced is false when non-empty', () {
      final Map<String, dynamic> body = <String, dynamic>{
        ..._quoteBody(),
        'unavailable_cart_ids': <int>[101, 102],
      };

      final OrderQuoteModel quote = OrderQuoteModel.fromJson(body);

      expect(quote.unavailableCartIds, <int>[101, 102]);
      expect(quote.canBePlaced, isFalse);
    });

    test('defaults to placeable when neither constraint is violated', () {
      final OrderQuoteModel quote = OrderQuoteModel.fromJson(_quoteBody());

      expect(quote.belowMinimumOrder, isFalse);
      expect(quote.unavailableCartIds, isEmpty);
      expect(quote.canBePlaced, isTrue);
    });
  });

  group('CheckoutRepositoryImpl.getQuote', () {
    test('posts to the quote endpoint in the browsing zone', () async {
      final FakeDioConsumer consumer = FakeDioConsumer(response: _quoteBody());
      final _FakeZoneRepository zone = _FakeZoneRepository();
      final CheckoutRepositoryImpl repository = CheckoutRepositoryImpl(
        remote: CheckoutRemoteDataSourceImpl(consumer: consumer),
        zoneRepository: zone,
      );

      final Either<Failure, OrderQuote> result = await repository.getQuote(
        const QuoteRequest(storeId: 7, distanceKm: 3),
      );

      expect(consumer.lastPath, ApiEndpoints.orderQuote);
      expect(zone.calls, 1);
      expect(result.isRight(), isTrue);
    });
  });

  group('PlacedOrderModel.fromJson', () {
    test('reads the order id and the misspelled total_ammount', () {
      final PlacedOrderModel order =
          PlacedOrderModel.fromJson(<String, dynamic>{
            'message': 'Order placed successfully!',
            'order_id': 100045,
            'total_ammount': '57.50',
            'status': 'pending',
          });

      expect(order.id, 100045);
      expect(order.totalAmount, 57.5);
    });

    // A 203 is a success status to Dio, so the refusal arrives as a body.
    test('a 203 refusal body throws ForbiddenException with its code', () {
      expect(
        () => PlacedOrderModel.fromJson(
          _refusal('order_amount', 'Amount crossed maximum cod order amount'),
        ),
        throwsA(
          const ForbiddenException(
            message: 'Amount crossed maximum cod order amount',
            code: 'order_amount',
          ),
        ),
      );
    });

    test('throws ServerException without an order id', () {
      expect(
        () => PlacedOrderModel.fromJson(<String, dynamic>{'message': 'ok'}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('CheckoutRepositoryImpl.placeOrder', () {
    late FakeDioConsumer consumer;
    late _FakeZoneRepository zone;
    late CheckoutRepositoryImpl repository;

    setUp(() {
      consumer = FakeDioConsumer(
        response: <String, dynamic>{'order_id': 9, 'total_ammount': 52.5},
      );
      zone = _FakeZoneRepository();
      repository = CheckoutRepositoryImpl(
        remote: CheckoutRemoteDataSourceImpl(consumer: consumer),
        zoneRepository: zone,
      );
    });

    test('posts the order in the address zone, leaving the browsing zone '
        'alone', () async {
      zone.answer = const Left<Failure, List<int>>(ZoneUnavailableFailure());

      final Either<Failure, PlacedOrder> result = await repository.placeOrder(
        _request,
        idempotencyKey: _key,
      );

      expect(zone.calls, 0);
      expect(consumer.lastPath, ApiEndpoints.orderPlace);
      expect(consumer.lastBody, const PlaceOrderBody(_request).toJson());
      expect(consumer.lastHeaders, <String, String>{
        'Idempotency-Key': _key,
        'moduleId': '1',
        'zoneId': '[2]',
      });
      expect(
        result.fold((_) => null, (PlacedOrder o) => o.props),
        const PlacedOrder(id: 9, totalAmount: 52.5).props,
      );
    });

    test('a 203 refusal becomes a ForbiddenFailure', () async {
      consumer.response = _refusal('order_amount', 'Too much');

      final Either<Failure, PlacedOrder> result = await repository.placeOrder(
        _request,
        idempotencyKey: _key,
      );

      expect(
        result,
        const Left<Failure, PlacedOrder>(
          ForbiddenFailure(message: 'Too much', code: 'order_amount'),
        ),
      );
    });

    test('a 403 out-of-zone refusal keeps its code', () async {
      consumer.error = const ForbiddenException(
        message: 'Out of coverage!',
        code: 'coordinates',
      );

      final Either<Failure, PlacedOrder> result = await repository.placeOrder(
        _request,
        idempotencyKey: _key,
      );

      expect(
        result,
        const Left<Failure, PlacedOrder>(
          ForbiddenFailure(message: 'Out of coverage!', code: 'coordinates'),
        ),
      );
    });

    test('without an address zone, the order goes out in the browsing '
        'zone', () async {
      const OrderRequest noZone = OrderRequest(
        storeId: 7,
        orderAmount: 42.5,
        distanceKm: 3.14159,
        deliveryAddress: 'Olaya St 12, Riyadh',
        location: GeoPoint(latitude: 24.71, longitude: 46.68),
        contactPersonName: 'Sara Customer',
        contactPersonNumber: '+966512345678',
      );

      await repository.placeOrder(noZone, idempotencyKey: _key);

      expect(zone.calls, 1);
      expect(consumer.lastHeaders, <String, String>{'Idempotency-Key': _key});
    });

    test('without an address zone or a browsing zone, nothing is '
        'posted', () async {
      zone.answer = const Left<Failure, List<int>>(ZoneUnavailableFailure());
      const OrderRequest noZone = OrderRequest(
        storeId: 7,
        orderAmount: 42.5,
        distanceKm: 3.14159,
        deliveryAddress: 'Olaya St 12, Riyadh',
        location: GeoPoint(latitude: 24.71, longitude: 46.68),
        contactPersonName: 'Sara Customer',
        contactPersonNumber: '+966512345678',
      );

      final Either<Failure, PlacedOrder> result = await repository.placeOrder(
        noZone,
        idempotencyKey: _key,
      );

      expect(
        result,
        const Left<Failure, PlacedOrder>(ZoneUnavailableFailure()),
      );
      expect(consumer.lastPath, isNull);
    });
  });
}
