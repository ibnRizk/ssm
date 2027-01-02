import '../../injection_container.dart';
import 'data/datasources/payments_remote_data_source.dart';
import 'data/repos/payments_repository_impl.dart';
import 'domain/entities/online_payment.dart';
import 'domain/repos/payments_repository.dart';
import 'presentation/cubit/payment_availability_cubit.dart';
import 'presentation/cubit/payment_cubit.dart';

/// Per-feature registration. See `home_injection.dart` for the convention.
///
/// [PaymentCubit] is scoped to the payment route; the availability cubit to
/// each screen that offers a choice of payment.
Future<void> initPaymentsFeatureInjection() async {
  /// Cubits
  ServiceLocator.instance
      .registerFactoryParam<PaymentCubit, PaymentRequest, void>(
        (PaymentRequest request, _) => PaymentCubit(
          request: request,
          repository: ServiceLocator.instance(),
        ),
      );
  ServiceLocator.instance.registerFactory<PaymentAvailabilityCubit>(
    () => PaymentAvailabilityCubit(repository: ServiceLocator.instance()),
  );

  /// Repository
  ServiceLocator.instance.registerLazySingleton<PaymentsRepository>(
    () => PaymentsRepositoryImpl(remote: ServiceLocator.instance()),
  );

  /// DataSource
  ServiceLocator.instance.registerLazySingleton<PaymentsRemoteDataSource>(
    () => PaymentsRemoteDataSourceImpl(consumer: ServiceLocator.instance()),
  );
}
