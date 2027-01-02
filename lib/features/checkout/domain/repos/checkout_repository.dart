import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../entities/order_quote.dart';
import '../entities/order_request.dart';

/// Refusal codes the backend sends for `order/place`, as
/// [ForbiddenFailure.code] (HTTP 403, or a 203 whose body is an error).
abstract final class OrderRefusalCode {
  /// The address is outside the store's delivery zone.
  static const String coordinates = 'coordinates';

  /// The total is above the zone's cash-on-delivery maximum.
  static const String orderAmount = 'order_amount';
}

/// Whether a quote or place refusal says the store isn't taking orders
/// right now (closed by its hours or the merchant's availability switch).
///
/// The backend answers that with a 422 (or a legacy 403) whose code isn't
/// documented, so this matches leniently: a code or message mentioning the
/// store being closed or unavailable, in either language. Its message is
/// shown as is; the screen adds a way back to the store.
bool isStoreUnavailableRefusal(Failure failure) {
  final (String? code, String? message) = switch (failure) {
    ServerFailure(:final code, :final message) => (code, message),
    ForbiddenFailure(:final code, :final message) => (code, message),
    _ => (null, null),
  };
  final String haystack = '${code ?? ''} ${message ?? ''}'.toLowerCase();
  if (haystack.trim().isEmpty) return false;
  return RegExp(
    r'closed|not[\s_-]?open|unavailable|not[\s_-]?available|not[\s_-]?accepting'
    r'|مغلق|غير متاح|لا يستقبل',
  ).hasMatch(haystack);
}

/// 409 codes of `order/place`'s idempotency, as [ConflictFailure.code].
abstract final class IdempotencyCode {
  /// The first request with this key is still being processed — its
  /// outcome isn't known yet; retry later with the same key.
  static const String inProgress = 'order_in_progress';

  /// The key was already used with a different body.
  static const String conflict = 'idempotency_conflict';
}

abstract class CheckoutRepository {
  /// The authoritative price breakdown of the cart — what the checkout
  /// shows. Unknown store or empty cart: [NotFoundFailure] or a 422
  /// [ServerFailure] carrying the server's message.
  Future<Either<Failure, OrderQuote>> getQuote(QuoteRequest request);

  /// Places the cart as a delivery order, cash or to be paid online (see
  /// [OrderRequest.paymentMethod]). Business-rule refusals come back as
  /// [ForbiddenFailure] — see [OrderRefusalCode].
  ///
  /// [idempotencyKey] identifies this checkout attempt: sent again with the
  /// same request after a lost answer, the server replays the first result
  /// instead of creating a second order. See [IdempotencyCode].
  Future<Either<Failure, PlacedOrder>> placeOrder(
    OrderRequest request, {
    required String idempotencyKey,
  });
}
