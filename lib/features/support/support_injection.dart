import '../../core/utils/localized_text_current.dart';
import '../../injection_container.dart';
import 'data/datasources/support_remote_data_source.dart';
import 'data/repos/support_repository_impl.dart';
import 'domain/repos/support_repository.dart';
import 'presentation/cubit/support_cubit.dart';

/// Per-feature registration. See `home_injection.dart` for the convention.
///
/// [SupportCubit] is screen-scoped — provided at the help & support route
/// in `AppRoutes`.
Future<void> initSupportFeatureInjection() async {
  /// Cubits
  ServiceLocator.instance.registerFactory<SupportCubit>(
    () => SupportCubit(repository: ServiceLocator.instance()),
  );

  /// Repository
  ServiceLocator.instance.registerLazySingleton<SupportRepository>(
    () => SupportRepositoryImpl(remote: ServiceLocator.instance()),
  );

  /// DataSource
  ServiceLocator.instance.registerLazySingleton<SupportRemoteDataSource>(
    () => SupportRemoteDataSourceImpl(
      consumer: ServiceLocator.instance(),
      languageCode: () => currentLanguageCode,
    ),
  );
}
