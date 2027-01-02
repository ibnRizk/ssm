import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/delivery/delivery_point.dart';
import '../../../../core/delivery/delivery_point_repository.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/location/location_repository.dart';
import '../../../../core/utils/uuid.dart';
import '../../../cart/domain/entities/cart.dart';
import '../../domain/entities/order_quote.dart';
import '../../domain/entities/order_request.dart';
import '../../domain/repos/checkout_repository.dart';
import 'checkout_state.dart';

/// Screen-scoped (one per checkout route). The screen hands over the cart
/// from its `CartCubit` ([updateCart]). The order goes to a one-time
/// location — the GPS fix by default, or a pin the customer drops — which
/// the server checks for the cart's store; every change of cart or
/// location is re-quoted, and the order can only be placed on a ready
/// quote — the customer always confirms the server's total.
class CheckoutCubit extends Cubit<CheckoutState> {
  final CheckoutRepository checkoutRepository;
  final DeliveryPointRepository deliveryPointRepository;
  final LocationRepository locationRepository;

  /// One per checkout attempt; swapped in tests for predictable keys.
  final String Function() newIdempotencyKey;

  CheckoutCubit({
    required this.checkoutRepository,
    required this.deliveryPointRepository,
    required this.locationRepository,
    this.newIdempotencyKey = uuidV4,
  }) : super(const CheckoutState());

  int _noticeSeq = 0;

  /// Bumped per quote request, so a slow answer for a location the
  /// customer has since changed is dropped.
  int _quoteSeq = 0;

  /// Bumped per location attempt, for the same reason.
  int _locationSeq = 0;

  Cart? _cart;

  /// The last spot asked for — checked again when the cart's store changes.
  (GeoPoint, DeliveryPointSource)? _spot;

  /// Whether the first GPS read has been started.
  bool _located = false;

  /// The last placing attempt whose outcome is unknown (lost answer). The
  /// same request is retried with the same key so the server can't create
  /// a second order; any other request gets a new key.
  (OrderRequest, String)? _attempt;

  int? get _storeId => _cart?.lines.firstOrNull?.storeId;

  /// The cart as it now is. Only a changed cart is re-quoted; a cart from
  /// another store has the location checked again first.
  Future<void> updateCart(Cart cart) async {
    if (cart == _cart) return;
    final int? storeBefore = _storeId;
    _cart = cart;
    if (!_located) {
      _located = true;
      return useCurrentLocation();
    }
    if (_storeId != storeBefore && _spot != null) {
      final (GeoPoint point, DeliveryPointSource source) = _spot!;
      return _check(point, source);
    }
    await _requote();
  }

  /// Deliver to where the device is now.
  Future<void> useCurrentLocation() async {
    if (state.placedOrder != null) return;
    final int seq = ++_locationSeq;
    _setDelivery(const DeliveryPointLocating());
    final Either<Failure, GeoPoint> fix = await locationRepository
        .getCurrentLocation();
    if (isClosed || seq != _locationSeq) return;
    await fix.fold(
      (Failure failure) async => _setDelivery(DeliveryPointFailed(failure)),
      (GeoPoint point) =>
          _check(point, DeliveryPointSource.currentLocation, seq: seq),
    );
  }

  /// Deliver to a spot the customer dropped on the map.
  Future<void> usePin(GeoPoint point) =>
      _check(point, DeliveryPointSource.mapPin);

  /// Someone else receives the order; null for the customer themselves.
  void setRecipient(DeliveryRecipient? recipient) =>
      emit(state.copyWith(recipient: () => recipient));

  void setPaymentMethod(OrderPaymentMethod method) {
    if (state.placing || state.placedOrder != null) return;
    emit(state.copyWith(paymentMethod: method));
  }

  Future<void> retryQuote() => _requote();

  Future<void> _check(
    GeoPoint point,
    DeliveryPointSource source, {
    int? seq,
  }) async {
    if (state.placedOrder != null) return;
    final int current = seq ?? ++_locationSeq;
    _spot = (point, source);
    final int? storeId = _storeId;
    if (storeId == null) {
      // The cart isn't here yet: checked when it arrives.
      if (_cart == null) return _setDelivery(const DeliveryPointLocating());
      // A cart without a store can't be checked — say so, don't spin.
      _setDelivery(const DeliveryPointNone());
      return _requote();
    }
    _setDelivery(const DeliveryPointLocating());
    final Either<Failure, DeliveryPoint> result = await deliveryPointRepository
        .check(storeId: storeId, point: point);
    if (isClosed || current != _locationSeq) return;
    await result.fold(
      (Failure failure) async => _setDelivery(DeliveryPointFailed(failure)),
      (DeliveryPoint checked) async {
        _setDelivery(DeliveryPointReady(checked, source));
        await _requote();
      },
    );
  }

  /// A new location makes any quote stale at once.
  void _setDelivery(DeliveryPointStatus delivery) {
    _quoteSeq++;
    emit(
      state.copyWith(
        delivery: delivery,
        quote: switch (delivery) {
          DeliveryPointFailed() => const CheckoutQuoteUnavailable(
            CheckoutIssue.noDeliveryLocation,
          ),
          _ => const CheckoutQuotePending(),
        },
      ),
    );
  }

  /// Places [cart] at the quoted price. Ignored while an order is on its
  /// way, once one is placed, or without a ready quote for this very cart.
  Future<void> placeOrder(Cart cart) async {
    if (state.placing || state.placedOrder != null) return;
    if (cart != _cart) return updateCart(cart);
    final CheckoutQuote quote = state.quote;
    if (quote is! CheckoutQuoteReady) return;
    final OrderRequest? request = _requestFor(cart, quote);
    if (request == null) return;

    final String key = switch (_attempt) {
      (final OrderRequest previous, final String key)
          when previous == request =>
        key,
      _ => newIdempotencyKey(),
    };
    _attempt = (request, key);

    emit(state.copyWith(placing: true));
    final Either<Failure, PlacedOrder> result = await checkoutRepository
        .placeOrder(request, idempotencyKey: key);
    if (!result.fold(_outcomeUnknown, (_) => false)) _attempt = null;
    if (isClosed) return;
    result.fold(
      (Failure failure) => emit(
        state.copyWith(
          placing: false,
          notice: CheckoutFailed(
            ++_noticeSeq,
            failure,
            online: request.paymentMethod == OrderPaymentMethod.online,
          ),
        ),
      ),
      (PlacedOrder order) =>
          emit(state.copyWith(placing: false, placedOrder: order)),
    );
  }

  /// The order may or may not exist — keep the key for the retry.
  static bool _outcomeUnknown(Failure failure) => switch (failure) {
    NetworkFailure() || ServerFailure() => true,
    ConflictFailure(:final String? code) => code == IdempotencyCode.inProgress,
    _ => false,
  };

  Future<void> _requote() async {
    if (state.placedOrder != null) return;
    final Cart? cart = _cart;
    if (cart == null || state.delivery is DeliveryPointLocating) {
      return _setQuote(const CheckoutQuotePending());
    }
    final DeliveryPoint? point = state.deliveryPoint;
    final CheckoutIssue? issue = _issueFor(cart, point);
    if (issue != null) return _setQuote(CheckoutQuoteUnavailable(issue));

    final int seq = ++_quoteSeq;
    _setQuote(const CheckoutQuoteLoading());
    final Either<Failure, OrderQuote> quote = await checkoutRepository.getQuote(
      QuoteRequest(storeId: point!.storeId, distanceKm: point.distanceKm),
    );
    if (isClosed || seq != _quoteSeq) return;
    _setQuote(
      quote.fold(
        CheckoutQuoteError.new,
        (OrderQuote q) => CheckoutQuoteReady(q, distanceKm: point.distanceKm),
      ),
    );
  }

  void _setQuote(CheckoutQuote quote) {
    if (quote is! CheckoutQuoteLoading) _quoteSeq++;
    emit(state.copyWith(quote: quote));
  }

  /// What stops [cart] from being quoted or ordered to [point]; null when
  /// nothing does.
  CheckoutIssue? _issueFor(Cart cart, DeliveryPoint? point) {
    if (cart.isEmpty) return CheckoutIssue.emptyCart;
    final int? storeId = _storeId;
    if (storeId == null) return CheckoutIssue.unknownStore;
    // A location checked for another store doesn't price this one.
    if (point == null || point.storeId != storeId) {
      return CheckoutIssue.noDeliveryLocation;
    }
    return null;
  }

  /// Null (with a notice) when something is missing.
  OrderRequest? _requestFor(Cart cart, CheckoutQuoteReady quote) {
    final DeliveryPoint? point = state.deliveryPoint;
    final CheckoutIssue? issue =
        _issueFor(cart, point) ??
        (quote.quote.belowMinimumOrder
            ? CheckoutIssue.belowMinimumOrder
            : null) ??
        (quote.quote.unavailableCartIds.isNotEmpty
            ? CheckoutIssue.unavailableItems
            : null);
    if (issue != null) {
      emit(state.copyWith(notice: CheckoutIncomplete(++_noticeSeq, issue)));
      return null;
    }
    final DeliveryRecipient? recipient = state.recipient;
    return OrderRequest(
      storeId: point!.storeId,
      orderAmount: quote.quote.total,
      distanceKm: quote.distanceKm,
      deliveryAddress: point.address,
      location: point.location,
      contactPersonName: recipient?.name ?? point.contactPersonName,
      contactPersonNumber: recipient?.phone ?? point.contactPersonNumber,
      zoneId: point.zoneId,
      paymentMethod: state.paysOnline
          ? OrderPaymentMethod.online
          : OrderPaymentMethod.cashOnDelivery,
    );
  }
}
