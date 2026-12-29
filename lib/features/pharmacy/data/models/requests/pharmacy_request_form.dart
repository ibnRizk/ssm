import 'package:dio/dio.dart';

import '../../../domain/entities/pharmacy_request.dart';
import '../../../domain/entities/prescription_image.dart';

/// `POST /customer/pharmacy-requests` as multipart form data: text fields,
/// plus the image as the `prescription` file part.
class PharmacyRequestForm {
  final PharmacyRequestDraft draft;

  const PharmacyRequestForm(this.draft);

  /// The text parts. Optional ones are left out rather than sent empty,
  /// which the backend would validate as present-but-blank.
  Map<String, String> get fields {
    final String? text = draft.requestText?.trim();
    final String? pharmacy = draft.pharmacyName?.trim();
    return <String, String>{
      if (draft.pharmacyStoreId case final int id) 'pharmacy_store_id': '$id',
      if (pharmacy != null && pharmacy.isNotEmpty) 'pharmacy_name': pharmacy,
      if (text != null && text.isNotEmpty) 'request_text': text,
      if (draft.recipientName case final String name) 'recipient_name': name,
      if (draft.recipientPhone case final String phone)
        'recipient_phone': phone,
      // One-time location: all three required, no customer_address_id.
      'delivery_address': draft.deliveryAddress,
      'latitude': '${draft.location.latitude}',
      'longitude': '${draft.location.longitude}',
    };
  }

  Future<FormData> toFormData() async {
    final FormData form = FormData();
    form.fields.addAll(fields.entries);
    final PrescriptionImage? image = draft.prescription;
    if (image != null) {
      form.files.add(
        MapEntry<String, MultipartFile>(
          'prescription',
          await MultipartFile.fromFile(
            image.path,
            filename: image.fileName,
            contentType: DioMediaType('image', mimeSubtype(image)),
          ),
        ),
      );
    }
    return form;
  }

  /// `jpg` is sent as the registered `image/jpeg`.
  static String mimeSubtype(PrescriptionImage image) =>
      image.extension == 'jpg' ? 'jpeg' : image.extension;
}
