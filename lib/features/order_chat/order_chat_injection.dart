import '../../core/session/session_cubit.dart';
import '../../core/session/session_state.dart';
import '../../injection_container.dart';
import 'data/datasources/order_chat_remote_data_source.dart';
import 'data/repos/order_chat_repository_impl.dart';
import 'domain/repos/order_chat_repository.dart';
import 'presentation/cubit/order_chat_cubit.dart';
import 'presentation/cubit/order_chat_images_cubit.dart';
import 'presentation/cubit/order_chat_unread_cubit.dart';

/// Per-feature registration. See `home_injection.dart` for the convention.
///
/// The chat cubits are screen-scoped (provided at the chat route); the
/// unread counter lives as long as the app (provided above the router).
Future<void> initOrderChatFeatureInjection() async {
  /// Cubits — `param1` is the order id.
  ServiceLocator.instance.registerFactoryParam<OrderChatCubit, int, void>(
    (int orderId, _) => OrderChatCubit(
      orderId: orderId,
      repository: ServiceLocator.instance(),
      realtime: ServiceLocator.instance(),
      push: ServiceLocator.instance(),
    ),
  );
  ServiceLocator.instance.registerFactoryParam<OrderChatImagesCubit, int, void>(
    (int orderId, _) => OrderChatImagesCubit(
      orderId: orderId,
      repository: ServiceLocator.instance(),
    ),
  );
  ServiceLocator.instance.registerLazySingleton<OrderChatUnreadCubit>(
    () => OrderChatUnreadCubit(
      realtime: ServiceLocator.instance(),
      push: ServiceLocator.instance(),
      signedOut: ServiceLocator.instance<SessionCubit>().stream.where(
        (SessionState session) => !session.isSignedIn,
      ),
    ),
  );

  /// Repository
  ServiceLocator.instance.registerLazySingleton<OrderChatRepository>(
    () => OrderChatRepositoryImpl(
      remote: ServiceLocator.instance(),
      photoPicker: ServiceLocator.instance(),
    ),
  );

  /// DataSource
  ServiceLocator.instance.registerLazySingleton<OrderChatRemoteDataSource>(
    () => OrderChatRemoteDataSourceImpl(consumer: ServiceLocator.instance()),
  );
}
