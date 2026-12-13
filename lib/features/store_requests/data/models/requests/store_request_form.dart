import 'package:dio/dio.dart';

import '../../../../../core/media/picked_photo.dart';
import '../../../domain/entities/store_request.dart';

/// `POST /customer/store-requests` as multipart form data: text fields,
/// plus every photo as an `images[]` file part.
class StoreRequestForm {
  final StoreRequestDraft draft;

  const StoreRequestForm(this.draft);

  /// The photos' part name — `[]` so the backend reads several as a list.
  static const String imagesField = 'images[]';

  /// The text parts. Optional ones are left out rather than sent empty,
  /// which the backend would validate as present-but-blank.
  Map<String, String> get fields {
    final StoreRequestDraft d = draft;
    return <String, String>{
      'store_id': '${d.storeId}',
      ..._optional('request_text', d.requestText),
      // One-time location: all three required, no saved address.
      'delivery_address': d.deliveryAddress,
      'latitude': '${d.location.latitude}',
      'longitude': '${d.location.longitude}',
      ..._optional('recipient_name', d.recipientName),
      ..._optional('recipient_phone', d.recipientPhone),
      ..._optional('delivery_note', d.deliveryNote),
    };
  }

  Future<FormData> toFormData() async {
    final FormData form = FormData();
    form.fields.addAll(fields.entries);
    for (final PickedPhoto photo in draft.photos) {
      form.files.add(
        MapEntry<String, MultipartFile>(
          imagesField,
          await MultipartFile.fromFile(
            photo.path,
            filename: photo.fileName,
            contentType: DioMediaType('image', photo.mimeSubtype),
          ),
        ),
      );
    }
    return form;
  }

  static Map<String, String> _optional(String key, String? value) {
    final String? trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty
        ? const <String, String>{}
        : <String, String>{key: trimmed};
  }
}
