import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/features/store_requests/data/models/store_request_models.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';

void main() {
  group('StoreRequestModels.receiptFromJson', () {
    test('reads id and warning from the store_request wrapper', () {
      final StoreRequestReceipt r = StoreRequestModels.receiptFromJson(
        <String, dynamic>{
          'store_request': <String, dynamic>{'id': 51},
          'warning': 'Prices may vary.',
        },
      );

      expect(r.id, 51);
      expect(r.warning, 'Prices may vary.');
    });

    test('reads id from a data wrapper', () {
      final StoreRequestReceipt r = StoreRequestModels.receiptFromJson(
        <String, dynamic>{
          'data': <String, dynamic>{'id': 7},
        },
      );

      expect(r.id, 7);
    });

    test('no warning when the key is absent', () {
      final StoreRequestReceipt r = StoreRequestModels.receiptFromJson(
        <String, dynamic>{
          'store_request': <String, dynamic>{'id': 1},
        },
      );

      expect(r.warning, isNull);
    });

    test('throws ServerException when the id is missing', () {
      expect(
        () => StoreRequestModels.receiptFromJson(<String, dynamic>{
          'warning': 'x',
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('StoreRequestModels.detailsFromJson — full example', () {
    // The example body from the task description.
    final Map<String, dynamic> body = <String, dynamic>{
      'store_request': <String, dynamic>{
        'id': 51,
        'status': 'quoted',
        'status_label': <String, dynamic>{'ar': 'تم التسعير', 'en': 'Quoted'},
        'store': <String, dynamic>{
          'id': 26,
          'name': 'Fresh',
          'logo_full_url': 'https://x/y.png',
        },
        'request_text': '2 kg tomatoes',
        'images_count': 1,
        'quote_summary': 'tomatoes 12.00',
        'merchant_note': 'note',
        'rejection_reason': null,
        'items_amount': 18.5,
        'delivery_fee': '11.50', // string number
        'total_amount': 30.0,
        'currency': 'SAR',
        'quote_expires_at': '2026-12-14T10:30:00+03:00',
        'delivery_address': 'addr',
        'order_id': null,
        'created_at': '2026-12-13T09:30:00+03:00',
      },
    };

    late StoreRequestDetails details;

    setUp(() {
      details = StoreRequestModels.detailsFromJson(body);
    });

    test('reads the id', () {
      expect(details.id, 51);
    });

    test('status is quoted', () {
      expect(details.status, StoreRequestStatus.quoted);
    });

    test('statusLabel has both languages', () {
      expect(details.statusLabel?.resolve('ar'), 'تم التسعير');
      expect(details.statusLabel?.resolve('en'), 'Quoted');
    });

    test('store fields come from the nested store object', () {
      expect(details.storeId, 26);
      expect(details.storeName, 'Fresh');
      expect(details.storeLogoUrl, 'https://x/y.png');
    });

    test('request text and quote fields', () {
      expect(details.requestText, '2 kg tomatoes');
      expect(details.quoteSummary, 'tomatoes 12.00');
      expect(details.merchantNote, 'note');
    });

    test('imagesCount from images_count field', () {
      expect(details.imagesCount, 1);
    });

    test('rejection reason is null when not set', () {
      expect(details.rejectionReason, isNull);
    });

    test('amounts: string delivery_fee is parsed as double', () {
      expect(details.itemsAmount, 18.5);
      expect(details.deliveryFee, 11.5);
      expect(details.totalAmount, 30.0);
    });

    test('awaitsCustomer is true (quoted, no order yet)', () {
      expect(details.awaitsCustomer, isTrue);
    });

    test('dates are parsed', () {
      expect(details.quoteExpiresAt, isNotNull);
      expect(details.createdAt, isNotNull);
    });
  });

  group('StoreRequestModels.detailsFromJson — edge cases', () {
    test(
      'imagesCount falls back to images list length when images_count absent',
      () {
        final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
          <String, dynamic>{
            'id': 1,
            'images': <dynamic>[<String, dynamic>{}, <String, dynamic>{}],
          },
        );

        expect(d.imagesCount, 2);
      },
    );

    test('unknown status with order_id → accepted', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{
          'id': 1,
          'status': 'totally_unknown',
          'order_id': 100,
        },
      );

      expect(d.status, StoreRequestStatus.accepted);
      expect(d.orderId, 100);
    });

    test('unknown status without order_id → pending', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{'id': 1, 'status': 'whatever'},
      );

      expect(d.status, StoreRequestStatus.pending);
    });

    test('rejection_reason is mapped when present', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{'id': 1, 'rejection_reason': 'Out of season'},
      );

      expect(d.rejectionReason, 'Out of season');
    });

    test('order nested under order key is used for order_id', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{
          'id': 1,
          'order': <String, dynamic>{'id': 200},
        },
      );

      expect(d.orderId, 200);
      expect(d.status, StoreRequestStatus.accepted);
    });

    test('throws ServerException without an id', () {
      expect(
        () => StoreRequestModels.detailsFromJson(<String, dynamic>{
          'status': 'pending',
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('StoreRequestModels.acceptanceFromJson', () {
    test('reads order_id directly', () {
      final StoreQuoteAcceptance a = StoreRequestModels.acceptanceFromJson(
        <String, dynamic>{'order_id': 100, 'total': 30.0},
      );

      expect(a.orderId, 100);
      expect(a.total, 30.0);
    });

    test('reads order id from nested order object', () {
      final StoreQuoteAcceptance a = StoreRequestModels.acceptanceFromJson(
        <String, dynamic>{
          'order': <String, dynamic>{'id': 200, 'order_amount': 55.5},
        },
      );

      expect(a.orderId, 200);
      expect(a.total, 55.5);
    });

    test('throws ServerException when order_id is missing', () {
      expect(
        () => StoreRequestModels.acceptanceFromJson(<String, dynamic>{
          'total': 30,
        }),
        throwsA(isA<ServerException>()),
      );
    });

    test('throws ServerException when body is not a map', () {
      expect(
        () => StoreRequestModels.acceptanceFromJson('not-a-map'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('StoreRequestModels.statusFromWire', () {
    const Map<String, StoreRequestStatus> expected =
        <String, StoreRequestStatus>{
          'pending': StoreRequestStatus.pending,
          'submitted': StoreRequestStatus.pending,
          'new': StoreRequestStatus.pending,
          'quoted': StoreRequestStatus.quoted,
          'priced': StoreRequestStatus.quoted,
          'accepted': StoreRequestStatus.accepted,
          'ordered': StoreRequestStatus.accepted,
          'converted': StoreRequestStatus.accepted,
          'rejected': StoreRequestStatus.rejected,
          'store_rejected': StoreRequestStatus.rejected,
          'declined': StoreRequestStatus.declined,
          'customer_rejected': StoreRequestStatus.declined,
          'quote_rejected': StoreRequestStatus.declined,
          'cancelled': StoreRequestStatus.cancelled,
          'canceled': StoreRequestStatus.cancelled,
          'expired': StoreRequestStatus.cancelled,
        };

    test('every known spelling maps to a status', () {
      for (final MapEntry<String, StoreRequestStatus> e in expected.entries) {
        expect(
          StoreRequestModels.statusFromWire(e.key),
          e.value,
          reason: e.key,
        );
      }
    });

    test('null for unknown spellings', () {
      expect(StoreRequestModels.statusFromWire('xyz'), isNull);
      expect(StoreRequestModels.statusFromWire(null), isNull);
    });

    test('case-insensitive matching', () {
      expect(
        StoreRequestModels.statusFromWire('PENDING'),
        StoreRequestStatus.pending,
      );
      expect(
        StoreRequestModels.statusFromWire('Quoted'),
        StoreRequestStatus.quoted,
      );
    });
  });

  group('StoreRequestModels.pageFromJson', () {
    Map<String, dynamic> row(int id, String status, {Object? total}) =>
        <String, dynamic>{
          'id': id,
          'status': status,
          'status_label': <String, dynamic>{'ar': 'عربي $id', 'en': 'En $id'},
          'store': <String, dynamic>{'id': 30, 'name': 'Tamimi'},
          'total_amount': total,
          'currency': 'SAR',
          'submitted_at': '2026-12-13T23:43:55+00:00',
        };

    test('reads every row of store_requests with total_size', () {
      final StoreRequestsPage page = StoreRequestModels.pageFromJson(
        <String, dynamic>{
          'total_size': 4,
          'limit': 15,
          'offset': 1,
          'store_requests': <dynamic>[
            row(9, 'pending'),
            row(7, 'quoted', total: '90.00'),
          ],
        },
      );

      expect(page.totalSize, 4);
      expect(page.requests.map((StoreRequestDetails r) => r.id), <int>[9, 7]);
      expect(page.requests.first.storeName, 'Tamimi');
      expect(page.requests.first.totalAmount, isNull);
      expect(page.requests.last.totalAmount, 90.0);
      expect(page.requests.last.statusLabel?.translations['en'], 'En 7');
      expect(
        page.requests.first.createdAt,
        isNotNull,
        reason: 'submitted_at stands in for created_at',
      );
      expect(page.hasMoreAfter(2), isTrue);
    });

    test('maps every status', () {
      final StoreRequestsPage page = StoreRequestModels.pageFromJson(
        <String, dynamic>{
          'store_requests': <dynamic>[
            row(1, 'pending'),
            row(2, 'quoted'),
            row(3, 'accepted'),
            row(4, 'rejected'),
            row(5, 'declined'),
            row(6, 'cancelled'),
          ],
        },
      );

      expect(
        page.requests.map((StoreRequestDetails r) => r.status),
        StoreRequestStatus.values,
      );
    });

    test('skips rows without an id; total falls back to the rows read', () {
      final StoreRequestsPage page = StoreRequestModels.pageFromJson(
        <String, dynamic>{
          'store_requests': <dynamic>[
            row(9, 'pending'),
            <String, dynamic>{'status': 'pending'},
            'junk',
          ],
        },
      );

      expect(page.requests.single.id, 9);
      expect(page.totalSize, 1);
      expect(page.hasMoreAfter(1), isFalse);
    });

    test('reads rows under data, or a bare list', () {
      expect(
        StoreRequestModels.pageFromJson(<String, dynamic>{
          'data': <dynamic>[row(1, 'pending')],
        }).requests,
        hasLength(1),
      );
      expect(
        StoreRequestModels.pageFromJson(<dynamic>[row(1, 'pending')]).requests,
        hasLength(1),
      );
    });

    test('an empty page ends the list', () {
      final StoreRequestsPage page = StoreRequestModels.pageFromJson(
        <String, dynamic>{'total_size': 10, 'store_requests': <dynamic>[]},
      );

      expect(page.hasMoreAfter(0), isFalse);
    });

    test('throws ServerException without a list', () {
      expect(
        () =>
            StoreRequestModels.pageFromJson(<String, dynamic>{'message': 'x'}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('StoreRequestModels.imageIndexesFromJson', () {
    test("reads the server's own (1-based) index from private image URLs", () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{
          'id': 7,
          'images_count': 1,
          'images': <dynamic>[
            'https://api.ssm-sa.com/api/v1/customer/store-requests/7/images/1',
          ],
        },
      );

      expect(d.imageIndexes, <int>[1]);
      expect(d.photoIndexes, <int>[1]);
    });

    test('reads url / full_url / index from object entries', () {
      expect(
        StoreRequestModels.imageIndexesFromJson(<dynamic>[
          <String, dynamic>{
            'url': '/api/v1/customer/store-requests/7/images/1',
          },
          <String, dynamic>{
            'full_url': 'https://x/customer/store-requests/7/images/2?sig=a',
          },
          <String, dynamic>{'index': 3},
        ]),
        <int>[1, 2, 3],
      );
    });

    test('an entry without an index drops them all, so 0-based is used', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{
          'id': 7,
          'images': <dynamic>[
            'https://x/customer/store-requests/7/images/1',
            <String, dynamic>{},
          ],
        },
      );

      expect(d.imageIndexes, isEmpty);
      expect(d.photoIndexes, <int>[0, 1]);
    });

    test('without images, photos are numbered 0 … images_count − 1', () {
      final StoreRequestDetails d = StoreRequestModels.detailsFromJson(
        <String, dynamic>{'id': 7, 'images_count': 2},
      );

      expect(d.photoIndexes, <int>[0, 1]);
    });
  });
}
