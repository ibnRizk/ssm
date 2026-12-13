import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';

const PickedPhoto _photo = PickedPhoto(
  path: '/tmp/a.jpg',
  fileName: 'a.jpg',
  sizeBytes: 1024,
);

StoreRequestDetails _details({
  int id = 51,
  StoreRequestStatus status = StoreRequestStatus.pending,
  int? orderId,
  double? itemsAmount,
  double? deliveryFee,
  double? totalAmount,
}) => StoreRequestDetails(
  id: id,
  status: status,
  orderId: orderId,
  itemsAmount: itemsAmount,
  deliveryFee: deliveryFee,
  totalAmount: totalAmount,
);

void main() {
  group('StoreRequestDraft.hasContent', () {
    test('false when text is blank and there are no photos', () {
      expect(
        StoreRequestDraft.hasContent(requestText: '   ', photos: const <PickedPhoto>[]),
        isFalse,
      );
    });

    test('false when text is null and there are no photos', () {
      expect(
        StoreRequestDraft.hasContent(requestText: null, photos: const <PickedPhoto>[]),
        isFalse,
      );
    });

    test('true when text is non-blank', () {
      expect(
        StoreRequestDraft.hasContent(requestText: 'milk', photos: const <PickedPhoto>[]),
        isTrue,
      );
    });

    test('true when there is at least one photo (no text)', () {
      expect(
        StoreRequestDraft.hasContent(requestText: '', photos: <PickedPhoto>[_photo]),
        isTrue,
      );
    });

    test('true when both text and photos are present', () {
      expect(
        StoreRequestDraft.hasContent(requestText: 'milk', photos: <PickedPhoto>[_photo]),
        isTrue,
      );
    });
  });

  group('StoreRequestDetails.awaitsCustomer', () {
    test('true when status is quoted and no order yet', () {
      expect(
        _details(status: StoreRequestStatus.quoted).awaitsCustomer,
        isTrue,
      );
    });

    test('false when status is quoted but order already exists', () {
      expect(
        _details(status: StoreRequestStatus.quoted, orderId: 999).awaitsCustomer,
        isFalse,
      );
    });

    test('false when status is accepted', () {
      expect(
        _details(status: StoreRequestStatus.accepted, orderId: 999).awaitsCustomer,
        isFalse,
      );
    });

    test('false when status is pending', () {
      expect(
        _details(status: StoreRequestStatus.pending).awaitsCustomer,
        isFalse,
      );
    });
  });

  group('StoreRequestDetails.canCancel', () {
    test('true when status is pending and no order yet', () {
      expect(
        _details(status: StoreRequestStatus.pending).canCancel,
        isTrue,
      );
    });

    test('false when status is pending but order exists', () {
      expect(
        _details(status: StoreRequestStatus.pending, orderId: 1).canCancel,
        isFalse,
      );
    });

    test('false when status is quoted (store already priced)', () {
      expect(
        _details(status: StoreRequestStatus.quoted).canCancel,
        isFalse,
      );
    });

    test('false when status is cancelled', () {
      expect(
        _details(status: StoreRequestStatus.cancelled).canCancel,
        isFalse,
      );
    });
  });

  group('StoreRequestDetails.total', () {
    test('uses totalAmount when present', () {
      expect(
        _details(totalAmount: 30.0, itemsAmount: 18.5, deliveryFee: 11.5).total,
        30.0,
      );
    });

    test('falls back to items + delivery when totalAmount is absent', () {
      expect(
        _details(itemsAmount: 18.5, deliveryFee: 11.5).total,
        30.0,
      );
    });

    test('null when only itemsAmount is known (no delivery fee)', () {
      expect(_details(itemsAmount: 18.5).total, isNull);
    });

    test('null when nothing is known', () {
      expect(_details().total, isNull);
    });
  });

  group('StoreRequestDetails.hasQuote', () {
    test('true when itemsAmount is set', () {
      expect(_details(itemsAmount: 18.5).hasQuote, isTrue);
    });

    test('true when totalAmount is set even without itemsAmount', () {
      expect(_details(totalAmount: 30.0).hasQuote, isTrue);
    });

    test('false when neither amount is known', () {
      expect(_details().hasQuote, isFalse);
    });
  });
}
