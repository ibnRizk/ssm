import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/support_info.dart';
import '../../domain/repos/support_repository.dart';
import 'support_state.dart';

/// Screen-scoped (provided at the help & support route).
class SupportCubit extends Cubit<SupportState> {
  final SupportRepository repository;

  SupportCubit({required this.repository}) : super(const SupportLoading());

  bool _loading = false;

  /// The first load shows a spinner; a pull-to-refresh keeps what's shown,
  /// through a failure too.
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    final SupportState before = state;
    if (before is! SupportLoaded) emit(const SupportLoading());
    final Either<Failure, SupportInfo> result = await repository
        .getSupportInfo();
    _loading = false;
    if (isClosed) return;
    result.fold((Failure failure) {
      if (before is! SupportLoaded) emit(SupportError(failure));
    }, (SupportInfo info) => emit(SupportLoaded(info)));
  }
}
