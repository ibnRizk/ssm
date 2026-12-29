import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../entities/pharmacy_request_details.dart';

/// A sent pharmacy request, after the fact. (Sending one is
/// `PharmacyRepository.submit`.)
abstract class PharmacyRequestsRepository {
  /// [NotFoundFailure] for a request that isn't this customer's.
  Future<Either<Failure, PharmacyRequestDetails>> getRequest(int requestId);

  /// The prescription image the customer attached, as bytes — it's private,
  /// served only with the customer's token.
  Future<Either<Failure, Uint8List>> getPrescription(int requestId);

}
