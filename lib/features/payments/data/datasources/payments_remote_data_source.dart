import '../../../../core/api/api_endpoints.dart';
import '../../../../core/api/dio_consumer.dart';
import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/online_payment.dart';
import '../../domain/payment_links.dart';
import '../models/online_payment_model.dart';

abstract class PaymentsRemoteDataSource {
  Future<OnlinePaymentModel> createPayment(PaymentRequest request);

  Future<OnlinePaymentModel> getPayment(String paymentId);

  Future<bool> isOnlinePaymentEnabled();
}

class PaymentsRemoteDataSourceImpl implements PaymentsRemoteDataSource {
  final DioConsumer consumer;

  const PaymentsRemoteDataSourceImpl({required this.consumer});

  @override
  Future<OnlinePaymentModel> createPayment(PaymentRequest request) async =>
      OnlinePaymentModel.fromJson(
        await consumer.post(
          ApiEndpoints.moyasarPayments,
          body: <String, dynamic>{
            'type': request.subject.wire,
            'id': request.id,
            'callback': PaymentLinks.callback,
          },
        ),
      );

  @override
  Future<OnlinePaymentModel> getPayment(String paymentId) async =>
      OnlinePaymentModel.fromJson(
        await consumer.get(ApiEndpoints.moyasarPayment(paymentId)),
      );

  /// Only an explicit `digital_payment: false` switches it off: a config
  /// without the flag leaves the decision to the payment endpoint's 503.
  @override
  Future<bool> isOnlinePaymentEnabled() async {
    final dynamic json = await consumer.get(ApiEndpoints.businessConfig);
    if (json is! Map) throw const ServerException();
    return jsonBool(json['digital_payment']) ?? true;
  }
}
