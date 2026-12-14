import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/features/store_requests/data/datasources/store_requests_remote_data_source.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/core/location/geo_point.dart';

import '../../helpers/fake_dio_consumer.dart';

const int _requestId = 51;
const GeoPoint _loc = GeoPoint(latitude: 24.71, longitude: 46.68);
const String _key = 'test-idempotency-key';

final StoreRequestDraft _draft = const StoreRequestDraft(
  storeId: 26,
  deliveryAddress: 'Olaya, Riyadh',
  location: _loc,
);

Map<String, dynamic> _receiptBody() => <String, dynamic>{
  'store_request': <String, dynamic>{'id': _requestId},
};

Map<String, dynamic> _detailsBody() => <String, dynamic>{
  'store_request': <String, dynamic>{'id': _requestId, 'status': 'pending'},
};

void main() {
  late FakeDioConsumer consumer;
  late StoreRequestsRemoteDataSourceImpl sut;

  setUp(() {
    consumer = FakeDioConsumer();
    sut = StoreRequestsRemoteDataSourceImpl(consumer: consumer);
  });

  group('submit', () {
    setUp(() => consumer.response = _receiptBody());

    test('POSTs to the store-requests endpoint', () async {
      await sut.submit(_draft, idempotencyKey: _key);

      expect(consumer.lastPath, ApiEndpoints.storeRequests);
      expect(consumer.lastVerb, 'POST');
    });

    test('sends the Idempotency-Key header', () async {
      await sut.submit(_draft, idempotencyKey: _key);

      expect(
        consumer.lastHeaders,
        containsPair(StoreRequestsRemoteDataSourceImpl.idempotencyHeader, _key),
      );
    });

    test('uses the upload send timeout', () async {
      await sut.submit(_draft, idempotencyKey: _key);

      expect(
        consumer.lastSendTimeout,
        StoreRequestsRemoteDataSourceImpl.uploadTimeout,
      );
    });

    test('sends multipart form data, not a JSON body', () async {
      await sut.submit(_draft, idempotencyKey: _key);

      expect(consumer.lastFormData, isNotNull);
      expect(consumer.lastBody, isNull);
    });

    test('returns the parsed receipt', () async {
      final StoreRequestReceipt r = await sut.submit(
        _draft,
        idempotencyKey: _key,
      );

      expect(r.id, _requestId);
    });

    test('propagates ServerException from the consumer', () async {
      consumer.error = const ServerException(message: 'bad request');

      await expectLater(
        () => sut.submit(_draft, idempotencyKey: _key),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('getRequest', () {
    setUp(() => consumer.response = _detailsBody());

    test('GETs the correct request path', () async {
      await sut.getRequest(_requestId);

      expect(consumer.lastPath, ApiEndpoints.storeRequest(_requestId));
      expect(consumer.lastVerb, 'GET');
    });

    test('returns parsed details', () async {
      final StoreRequestDetails d = await sut.getRequest(_requestId);

      expect(d.id, _requestId);
    });
  });

  group('getImage', () {
    setUp(() => consumer.bytes = Uint8List.fromList(<int>[1, 2, 3]));

    test('fetches the indexed image path as bytes', () async {
      await sut.getImage(_requestId, 0);

      expect(consumer.lastPath, ApiEndpoints.storeRequestImage(_requestId, 0));
      expect(consumer.lastVerb, 'GET_BYTES');
    });

    test('uses the correct index', () async {
      await sut.getImage(_requestId, 2);

      expect(consumer.lastPath, ApiEndpoints.storeRequestImage(_requestId, 2));
    });

    test('returns the bytes', () async {
      final Uint8List bytes = await sut.getImage(_requestId, 0);

      expect(bytes, <int>[1, 2, 3]);
    });
  });

  group('acceptQuote', () {
    setUp(() => consumer.response = <String, dynamic>{'order_id': 100});

    test(
      'POSTs to the accept-quote path with Idempotency-Key header',
      () async {
        await sut.acceptQuote(_requestId, idempotencyKey: _key);

        expect(
          consumer.lastPath,
          ApiEndpoints.storeRequestAcceptQuote(_requestId),
        );
        expect(consumer.lastVerb, 'POST');
        expect(
          consumer.lastHeaders,
          containsPair(
            StoreRequestsRemoteDataSourceImpl.idempotencyHeader,
            _key,
          ),
        );
      },
    );

    test('returns parsed acceptance', () async {
      final StoreQuoteAcceptance a = await sut.acceptQuote(
        _requestId,
        idempotencyKey: _key,
      );

      expect(a.orderId, 100);
    });
  });

  group('rejectQuote', () {
    setUp(() => consumer.response = <String, dynamic>{});

    test('POSTs to the reject-quote path', () async {
      await sut.rejectQuote(_requestId);

      expect(
        consumer.lastPath,
        ApiEndpoints.storeRequestRejectQuote(_requestId),
      );
      expect(consumer.lastVerb, 'POST');
    });

    test('sends an empty body without a reason', () async {
      await sut.rejectQuote(_requestId);

      expect(consumer.lastBody, <String, dynamic>{});
    });

    test('sends the reason when given', () async {
      await sut.rejectQuote(_requestId, reason: 'Too expensive');

      expect(consumer.lastBody, <String, dynamic>{'reason': 'Too expensive'});
    });
  });

  group('getRequests', () {
    setUp(
      () => consumer.response = <String, dynamic>{
        'total_size': 1,
        'limit': 15,
        'offset': 1,
        'store_requests': <dynamic>[
          <String, dynamic>{'id': 9, 'status': 'pending'},
        ],
      },
    );

    test('GETs the customer list with limit and page', () async {
      final StoreRequestsPage page = await sut.getRequests(page: 1, limit: 15);

      expect(consumer.lastVerb, 'GET');
      expect(consumer.lastPath, ApiEndpoints.storeRequests);
      expect(consumer.lastQuery, containsPair('limit', 15));
      expect(consumer.lastQuery, containsPair('page', 1));
      expect(page.requests.single.id, 9);
    });
  });

  group('cancel', () {
    setUp(() => consumer.response = <String, dynamic>{});

    test('POSTs to the cancel path', () async {
      await sut.cancel(_requestId);

      expect(consumer.lastPath, ApiEndpoints.storeRequestCancel(_requestId));
      expect(consumer.lastVerb, 'POST');
    });
  });
}
