import '../../injection_container.dart';
import 'data/datasources/pharmacy_remote_data_source.dart';
import 'data/datasources/pharmacy_requests_remote_data_source.dart';
import 'data/datasources/prescription_picker_data_source.dart';
import 'data/repos/pharmacy_repository_impl.dart';
import 'data/repos/pharmacy_requests_repository_impl.dart';
import 'domain/repos/pharmacy_repository.dart';
import 'domain/repos/pharmacy_requests_repository.dart';
import 'presentation/cubit/pharmacy_order_cubit.dart';
import 'presentation/cubit/pharmacy_request_cubit.dart';

/// Per-feature registration. See `home_injection.dart` for the convention.
///
/// [PharmacyOrderCubit] is screen-scoped — provided at the pharmacy route
/// in `AppRoutes`. It also browses the catalog (for pharmacies) and checks
/// the delivery location (core), registered elsewhere.
Future<void> initPharmacyFeatureInjection() async {
  /// Cubits
  ServiceLocator.instance.registerFactory<PharmacyOrderCubit>(
    () => PharmacyOrderCubit(
      pharmacyRepository: ServiceLocator.instance(),
      catalogRepository: ServiceLocator.instance(),
      deliveryPointRepository: ServiceLocator.instance(),
      locationRepository: ServiceLocator.instance(),
    ),
  );

  /// One sent request — `param1` is its id.
  ServiceLocator.instance.registerFactoryParam<PharmacyRequestCubit, int, void>(
    (int requestId, _) => PharmacyRequestCubit(
      requestId: requestId,
      repository: ServiceLocator.instance(),
      realtime: ServiceLocator.instance(),
    ),
  );

  /// Repositories
  ServiceLocator.instance.registerLazySingleton<PharmacyRequestsRepository>(
    () => PharmacyRequestsRepositoryImpl(remote: ServiceLocator.instance()),
  );
  ServiceLocator.instance.registerLazySingleton<PharmacyRepository>(
    () => PharmacyRepositoryImpl(
      remote: ServiceLocator.instance(),
      picker: ServiceLocator.instance(),
    ),
  );

  /// DataSources
  ServiceLocator.instance.registerLazySingleton<PharmacyRemoteDataSource>(
    () => PharmacyRemoteDataSourceImpl(consumer: ServiceLocator.instance()),
  );
  ServiceLocator.instance.registerLazySingleton<PrescriptionPickerDataSource>(
    () => PrescriptionPickerDataSourceImpl(),
  );
  ServiceLocator.instance
      .registerLazySingleton<PharmacyRequestsRemoteDataSource>(
        () => PharmacyRequestsRemoteDataSourceImpl(
          consumer: ServiceLocator.instance(),
        ),
      );
}
