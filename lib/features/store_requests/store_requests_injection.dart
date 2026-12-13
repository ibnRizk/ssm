import '../../injection_container.dart';
import '../catalog/domain/entities/store.dart';
import 'data/datasources/store_requests_remote_data_source.dart';
import 'data/repos/store_requests_repository_impl.dart';
import 'domain/repos/store_requests_repository.dart';
import 'presentation/cubit/store_request_cubit.dart';
import 'presentation/cubit/store_request_form_cubit.dart';

/// Per-feature registration. See `home_injection.dart` for the convention.
///
/// Both cubits are screen-scoped — provided at their routes in `AppRoutes`.
/// The form also checks the delivery location and picks photos (core),
/// registered elsewhere.
Future<void> initStoreRequestsFeatureInjection() async {
  /// Cubits
  /// The form for one store — `param1` is the store.
  ServiceLocator.instance
      .registerFactoryParam<StoreRequestFormCubit, Store, void>(
        (Store store, _) => StoreRequestFormCubit(
          store: store,
          repository: ServiceLocator.instance(),
          deliveryPointRepository: ServiceLocator.instance(),
          locationRepository: ServiceLocator.instance(),
        ),
      );

  /// One sent request — `param1` is its id.
  ServiceLocator.instance.registerFactoryParam<StoreRequestCubit, int, void>(
    (int requestId, _) => StoreRequestCubit(
      requestId: requestId,
      repository: ServiceLocator.instance(),
      realtime: ServiceLocator.instance(),
    ),
  );

  /// Repositories
  ServiceLocator.instance.registerLazySingleton<StoreRequestsRepository>(
    () => StoreRequestsRepositoryImpl(
      remote: ServiceLocator.instance(),
      photoPicker: ServiceLocator.instance(),
    ),
  );

  /// DataSources
  ServiceLocator.instance.registerLazySingleton<StoreRequestsRemoteDataSource>(
    () => StoreRequestsRemoteDataSourceImpl(
      consumer: ServiceLocator.instance(),
    ),
  );
}
