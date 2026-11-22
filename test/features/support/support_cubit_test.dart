import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/support/domain/entities/support_info.dart';
import 'package:ssm/features/support/domain/repos/support_repository.dart';
import 'package:ssm/features/support/presentation/cubit/support_cubit.dart';
import 'package:ssm/features/support/presentation/cubit/support_state.dart';

/// Each call waits for the test to answer it.
class _FakeSupportRepository implements SupportRepository {
  Completer<Either<Failure, SupportInfo>> next =
      Completer<Either<Failure, SupportInfo>>();
  int calls = 0;

  @override
  Future<Either<Failure, SupportInfo>> getSupportInfo() {
    calls++;
    return next.future;
  }
}

const SupportInfo _info = SupportInfo(phone: '920000000');

void main() {
  late _FakeSupportRepository repository;
  late SupportCubit cubit;

  setUp(() {
    repository = _FakeSupportRepository();
    cubit = SupportCubit(repository: repository);
  });

  tearDown(() => cubit.close());

  Future<void> answer(Either<Failure, SupportInfo> result) async {
    repository.next.complete(result);
    await pumpEventQueue();
    repository.next = Completer<Either<Failure, SupportInfo>>();
  }

  test('starts loading and shows what the server sent', () async {
    expect(cubit.state, const SupportLoading());

    unawaited(cubit.load());
    await answer(const Right<Failure, SupportInfo>(_info));

    expect(cubit.state, const SupportLoaded(_info));
  });

  test('a failed first load is a retryable error', () async {
    unawaited(cubit.load());
    await answer(const Left<Failure, SupportInfo>(NetworkFailure()));

    expect(cubit.state, const SupportError(NetworkFailure()));
  });

  test('a failed refresh keeps what is shown', () async {
    unawaited(cubit.load());
    await answer(const Right<Failure, SupportInfo>(_info));

    unawaited(cubit.load());
    expect(cubit.state, const SupportLoaded(_info), reason: 'no spinner');
    await answer(const Left<Failure, SupportInfo>(NetworkFailure()));

    expect(cubit.state, const SupportLoaded(_info));
  });

  test('a second load while one runs sends nothing', () async {
    unawaited(cubit.load());
    unawaited(cubit.load());

    expect(repository.calls, 1);
    await answer(const Right<Failure, SupportInfo>(_info));
  });
}
