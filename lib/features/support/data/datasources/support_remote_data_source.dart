import '../../../../core/api/api_endpoints.dart';
import '../../../../core/api/dio_consumer.dart';
import '../../domain/entities/support_info.dart';
import '../models/support_info_model.dart';

abstract class SupportRemoteDataSource {
  Future<SupportInfo> getSupportInfo();
}

class SupportRemoteDataSourceImpl implements SupportRemoteDataSource {
  final DioConsumer consumer;

  /// The UI language, to pick from `{ar, en}` labels.
  final String Function() languageCode;

  const SupportRemoteDataSourceImpl({
    required this.consumer,
    required this.languageCode,
  });

  @override
  Future<SupportInfo> getSupportInfo() async => SupportInfoModel.fromJson(
    await consumer.get(ApiEndpoints.supportInfo),
    languageCode: languageCode(),
  );
}
