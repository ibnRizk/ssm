import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../entities/support_info.dart';

abstract class SupportRepository {
  /// `GET /customer/support-info` — public, so guests can reach support.
  Future<Either<Failure, SupportInfo>> getSupportInfo();
}
