import '../../../../../core/payments/order_payment.dart';
import '../../../domain/entities/order_request.dart';
import 'quote_order_body.dart';

/// The `POST /customer/order/place` body.
class PlaceOrderBody {
  final OrderRequest request;

  const PlaceOrderBody(this.request);

  static const String orderType = 'delivery';
  String get paymentMethod => switch (request.paymentMethod) {
    OrderPaymentMethod.cashOnDelivery => OrderPaymentWire.cashOnDelivery,
    OrderPaymentMethod.online => OrderPaymentWire.online,
  };

  /// Every delivery goes to a one-time location — saved addresses are gone.
  static const String addressType = 'current_location';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'order_type': orderType,
    'payment_method': paymentMethod,
    'store_id': request.storeId,
    'order_amount': request.orderAmount,
    // The distance the quote was made for, so the fee matches what the
    // customer saw.
    'distance': QuoteOrderBody.roundedDistance(request.distanceKm),
    'address': request.deliveryAddress,
    'latitude': request.location.latitude.toString(),
    'longitude': request.location.longitude.toString(),
    'address_type': addressType,
    // Left out, the server uses the signed-in customer's own.
    if (request.contactPersonName case final String name)
      'contact_person_name': name,
    if (request.contactPersonNumber case final String number)
      'contact_person_number': number,
  };
}
