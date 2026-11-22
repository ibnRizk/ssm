import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../entities/pharmacy_request_details.dart';

/// The 422 code `accept-quote` / `reject-quote` answer when the request
/// isn't quoted any more (already answered, cancelled, re-priced…). Comes
/// back as a [ServerFailure] whose `code` is this.
const String pharmacyQuoteNotActionableCode = 'pharmacy_quote_not_actionable';

/// A sent pharmacy request, after the fact: its quote and the customer's
/// answer to it. (Sending one is `PharmacyRepository.submit`.)
abstract class PharmacyRequestsRepository {
  /// [NotFoundFailure] for a request that isn't this customer's.
  Future<Either<Failure, PharmacyRequestDetails>> getRequest(int requestId);

  /// The prescription image the customer attached, as bytes — it's private,
  /// served only with the customer's token.
  Future<Either<Failure, Uint8List>> getPrescription(int requestId);

  /// Accepts the quote; the answer is the order it became. A request that
  /// isn't quoted any more is a [ServerFailure] with
  /// [pharmacyQuoteNotActionableCode].
  Future<Either<Failure, PharmacyQuoteAcceptance>> acceptQuote(int requestId);

  /// Turns the quote down. Same refusal as [acceptQuote].
  Future<Either<Failure, Unit>> rejectQuote(int requestId);
}
