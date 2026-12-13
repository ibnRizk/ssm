import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/store_requests/data/models/requests/store_request_form.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';

const GeoPoint _location = GeoPoint(latitude: 24.71, longitude: 46.68);

StoreRequestDraft _draft({
  String? requestText = 'milk',
  String? recipientName = 'Sara',
  String? recipientPhone = '+966512345678',
  String? deliveryNote,
  List<PickedPhoto> photos = const <PickedPhoto>[],
}) => StoreRequestDraft(
  storeId: 26,
  deliveryAddress: 'Olaya, Riyadh',
  location: _location,
  requestText: requestText,
  photos: photos,
  recipientName: recipientName,
  recipientPhone: recipientPhone,
  deliveryNote: deliveryNote,
);

void main() {
  group('StoreRequestForm.fields — always-present keys', () {
    test('store_id, delivery_address, latitude and longitude are always sent', () {
      final Map<String, String> fields = StoreRequestForm(_draft()).fields;

      expect(fields, containsPair('store_id', '26'));
      expect(fields, containsPair('delivery_address', 'Olaya, Riyadh'));
      expect(fields, containsPair('latitude', '24.71'));
      expect(fields, containsPair('longitude', '46.68'));
    });
  });

  group('StoreRequestForm.fields — optional keys', () {
    test('request_text is included when non-blank', () {
      final Map<String, String> fields = StoreRequestForm(_draft(requestText: '  milk  ')).fields;

      expect(fields, containsPair('request_text', 'milk'));
    });

    test('request_text is omitted when blank', () {
      expect(
        StoreRequestForm(_draft(requestText: '   ')).fields.keys,
        isNot(contains('request_text')),
      );
    });

    test('request_text is omitted when null', () {
      expect(
        StoreRequestForm(_draft(requestText: null)).fields.keys,
        isNot(contains('request_text')),
      );
    });

    test('recipient_name is included when non-blank', () {
      expect(
        StoreRequestForm(_draft(recipientName: 'Ali')).fields,
        containsPair('recipient_name', 'Ali'),
      );
    });

    test('recipient_name is omitted when null', () {
      expect(
        StoreRequestForm(_draft(recipientName: null)).fields.keys,
        isNot(contains('recipient_name')),
      );
    });

    test('recipient_phone is omitted when null', () {
      expect(
        StoreRequestForm(_draft(recipientPhone: null)).fields.keys,
        isNot(contains('recipient_phone')),
      );
    });

    test('delivery_note is included when non-blank', () {
      expect(
        StoreRequestForm(_draft(deliveryNote: 'ring bell')).fields,
        containsPair('delivery_note', 'ring bell'),
      );
    });

    test('delivery_note is omitted when null', () {
      expect(
        StoreRequestForm(_draft(deliveryNote: null)).fields.keys,
        isNot(contains('delivery_note')),
      );
    });
  });

  group('StoreRequestForm.fields — forbidden keys', () {
    test('customer_address_id is never present', () {
      expect(
        StoreRequestForm(_draft()).fields.keys,
        isNot(contains('customer_address_id')),
      );
    });
  });

  group('StoreRequestForm.imagesField', () {
    test('is images[]', () {
      expect(StoreRequestForm.imagesField, 'images[]');
    });
  });

  group('StoreRequestForm.toFormData — photos', () {
    test('each photo is attached under images[]', () async {
      final Directory dir = await Directory.systemTemp.createTemp('sr_form');
      addTearDown(() => dir.delete(recursive: true));
      final File file1 = File('${dir.path}/a.jpg')
        ..writeAsBytesSync(<int>[1, 2, 3]);
      final File file2 = File('${dir.path}/b.png')
        ..writeAsBytesSync(<int>[4, 5, 6]);

      final StoreRequestDraft draftWithPhotos = _draft(
        photos: <PickedPhoto>[
          PickedPhoto(path: file1.path, fileName: 'a.jpg', sizeBytes: 3),
          PickedPhoto(path: file2.path, fileName: 'b.png', sizeBytes: 3),
        ],
      );
      final FormData form = await StoreRequestForm(draftWithPhotos).toFormData();

      final List<String> keys = form.files.map((MapEntry<String, MultipartFile> e) => e.key).toList();
      expect(keys, everyElement(equals(StoreRequestForm.imagesField)));
      expect(form.files, hasLength(2));

      final MultipartFile first = form.files[0].value;
      expect(first.filename, 'a.jpg');
      expect(first.contentType.toString(), 'image/jpeg');

      final MultipartFile second = form.files[1].value;
      expect(second.filename, 'b.png');
      expect(second.contentType.toString(), 'image/png');
    });

    test('no file parts when the draft has no photos', () async {
      final FormData form = await StoreRequestForm(_draft()).toFormData();

      expect(form.files, isEmpty);
    });

    test('text fields are present in form data', () async {
      final FormData form = await StoreRequestForm(_draft()).toFormData();

      expect(
        Map<String, String>.fromEntries(form.fields),
        containsPair('store_id', '26'),
      );
    });
  });
}
