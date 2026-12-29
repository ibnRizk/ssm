import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../entities/pharmacy_request.dart';
import '../entities/prescription_image.dart';

abstract class PharmacyRepository {
  /// Sends [draft] as multipart form data; the receipt carries the order it
  /// became. A location no zone covers, or a request without text or image,
  /// answers 422 — a failure carrying the backend's message.
  Future<Either<Failure, PharmacyRequestReceipt>> submit(
    PharmacyRequestDraft draft,
  );

  /// Lets the customer photograph or pick a prescription. `Right(null)`
  /// when they cancelled; a [MediaPickerFailure] when the camera or
  /// gallery couldn't be opened (e.g. access denied).
  Future<Either<Failure, PrescriptionImage?>> pickPrescription(
    PhotoSource source,
  );
}
