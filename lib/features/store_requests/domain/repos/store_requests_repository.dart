import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../entities/store_request.dart';
import '../entities/store_request_details.dart';

/// The 422 codes the store-request endpoints answer with, carried as the
/// failure's `code`.
abstract final class StoreRequestErrorCode {
  /// `accept-quote` / `reject-quote` on a request that isn't quoted any
  /// more (already answered, expired, cancelled).
  static const String quoteNotActionable = 'store_request_quote_not_actionable';

  /// `cancel` once the store priced it.
  static const String notCancellable = 'store_request_not_cancellable';

  /// The store's category doesn't take requests (any more).
  static const String notRequestBased = 'store_not_request_based';
}

/// Requests to stores whose category takes requests: send one, follow it,
/// and answer the store's quote. All need the customer's token.
abstract class StoreRequestsRepository {
  /// Rows per page of [getRequests].
  static const int pageSize = 15;

  /// The customer's requests ("My requests"), newest first; [page] is
  /// 1-based.
  Future<Either<Failure, StoreRequestsPage>> getRequests({
    required int page,
    int limit = pageSize,
  });

  /// Sends [draft] as multipart form data. Under the same
  /// [idempotencyKey] and body the server answers the same request again,
  /// so a retry after a lost answer never sends a second one. A pin outside
  /// the store's zone answers 422 `coordinates`.
  Future<Either<Failure, StoreRequestReceipt>> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  });

  /// [NotFoundFailure] for a request that isn't this customer's.
  Future<Either<Failure, StoreRequestDetails>> getRequest(int requestId);

  /// The [index]-th photo the customer attached (0-based), as bytes — the
  /// photos are private, served only with the customer's token.
  Future<Either<Failure, Uint8List>> getImage(int requestId, int index);

  /// Accepts the quote; the answer is the order it became. See
  /// [StoreRequestErrorCode.quoteNotActionable].
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  });

  /// Turns the quote down, with the customer's [reason] when they gave
  /// one. Same refusal as [acceptQuote].
  Future<Either<Failure, Unit>> rejectQuote(int requestId, {String? reason});

  /// Withdraws a request the store hasn't priced yet. See
  /// [StoreRequestErrorCode.notCancellable].
  Future<Either<Failure, Unit>> cancel(int requestId);

  /// Lets the customer photograph or pick up to [limit] photos. An empty
  /// list when they cancelled; a [MediaPickerFailure] when access was
  /// refused.
  Future<Either<Failure, List<PickedPhoto>>> pickPhotos(
    PhotoSource source, {
    required int limit,
  });
}
