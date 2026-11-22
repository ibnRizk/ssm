import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/support_info.dart';
import '../../domain/repos/support_repository.dart';
import '../datasources/support_remote_data_source.dart';

class SupportRepositoryImpl implements SupportRepository {
  final SupportRemoteDataSource remote;

  const SupportRepositoryImpl({required this.remote});

  @override
  Future<Either<Failure, SupportInfo>> getSupportInfo() =>
      safeApiCall(remote.getSupportInfo);
}
