import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/zone/zone_repository.dart';
import '../../../../core/zone/zone_scoped_call.dart';
import '../../domain/entities/order_quote.dart';
import '../../domain/entities/order_request.dart';
import '../../domain/repos/checkout_repository.dart';
import '../datasources/checkout_remote_data_source.dart';
import '../models/placed_order_model.dart';
import '../models/requests/place_order_body.dart';
import '../models/requests/quote_order_body.dart';

class CheckoutRepositoryImpl implements CheckoutRepository {
  final CheckoutRemoteDataSource remote;
  final ZoneRepository zoneRepository;

  CheckoutRepositoryImpl({required this.remote, required this.zoneRepository});

  /// Doesn't switch zones: the customer may still be comparing addresses,
  /// and the catalog shouldn't follow each one they look at.
  @override
  Future<Either<Failure, OrderQuote>> getQuote(QuoteRequest request) =>
      zoneRepository.inZone(() => remote.getQuote(QuoteOrderBody(request)));

  /// The order goes out in the delivery address's zone, so the `zoneId`
  /// header matches the coordinates sent. Only this request: the catalog
  /// keeps browsing the location the customer chose.
  @override
  Future<Either<Failure, PlacedOrder>> placeOrder(
    OrderRequest request, {
    required String idempotencyKey,
  }) {
    final int? zoneId = request.zoneId;
    Future<PlacedOrderModel> place() => remote.placeOrder(
      PlaceOrderBody(request),
      idempotencyKey: idempotencyKey,
      zoneIds: zoneId == null ? null : <int>[zoneId],
    );
    return zoneId == null ? zoneRepository.inZone(place) : safeApiCall(place);
  }
}
