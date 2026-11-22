import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/support_info.dart';

sealed class SupportState extends Equatable {
  const SupportState();

  @override
  List<Object?> get props => [];
}

final class SupportLoading extends SupportState {
  const SupportLoading();
}

final class SupportLoaded extends SupportState {
  final SupportInfo info;

  const SupportLoaded(this.info);

  @override
  List<Object?> get props => [info];
}

final class SupportError extends SupportState {
  final Failure failure;

  const SupportError(this.failure);

  @override
  List<Object?> get props => [failure];
}
