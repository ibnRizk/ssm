import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/env/app_env.dart';
import 'config/locale/app_localizations.dart';
import 'config/locale/locale_cubit.dart';
import 'core/api/app_interceptors.dart';
import 'core/app_config/app_config_remote_data_source.dart';
import 'core/app_config/app_config_repository.dart';
import 'core/app_config/app_config_repository_impl.dart';
import 'core/app_config/app_version.dart';
import 'core/app_config/installed_app.dart';
import 'core/api/auth_event_bus.dart';
import 'core/api/dio_consumer.dart';
import 'core/guest/guest_session_local_data_source.dart';
import 'core/guest/guest_session_manager.dart';
import 'core/guest/guest_session_remote_data_source.dart';
import 'core/delivery/delivery_point_remote_data_source.dart';
import 'core/delivery/delivery_point_repository.dart';
import 'core/delivery/delivery_point_repository_impl.dart';
import 'core/media/photo_picker_data_source.dart';
import 'core/location/delivery_location_cubit.dart';
import 'core/location/device_location_data_source.dart';
import 'core/location/location_repository.dart';
import 'core/location/location_repository_impl.dart';
import 'core/maps/maps_remote_data_source.dart';
import 'core/maps/maps_repository.dart';
import 'core/maps/maps_repository_impl.dart';
import 'core/maps/place_search_cubit.dart';
import 'core/maps/route_cubit.dart';
import 'core/push/local_notification_presenter.dart';
import 'core/push/push_messaging_data_source.dart';
import 'core/push/push_repository.dart';
import 'core/push/push_repository_impl.dart';
import 'core/push/push_token_remote_data_source.dart';
import 'core/realtime/realtime_repository.dart';
import 'core/realtime/realtime_repository_impl.dart';
import 'core/realtime/realtime_socket_data_source.dart';
import 'core/services/local_storage/app_secure_storage.dart';
import 'core/services/local_storage/app_shared_preferences.dart';
import 'core/session/session_cubit.dart';
import 'core/session/session_repository.dart';
import 'core/session/session_repository_impl.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/theme_cubit.dart';
import 'core/zone/zone_remote_data_source.dart';
import 'core/zone/delivery_location_repository.dart';
import 'core/zone/zone_repository.dart';
import 'core/zone/zone_repository_impl.dart';
import 'features/account/account_injection.dart';
import 'features/auth/auth_injection.dart';
import 'features/c2c_parcels/c2c_parcels_injection.dart';
import 'features/cart/cart_injection.dart';
import 'features/catalog/catalog_injection.dart';
import 'features/checkout/checkout_injection.dart';
import 'features/home/home_injection.dart';
import 'features/order_chat/order_chat_injection.dart';
import 'features/order_tracking/order_tracking_injection.dart';
import 'features/orders/orders_injection.dart';
import 'features/parcels/parcels_injection.dart';
import 'features/payments/payments_injection.dart';
import 'features/pharmacy/pharmacy_injection.dart';
import 'features/promotions/promotions_injection.dart';
import 'features/loyalty/loyalty_injection.dart';
import 'features/notifications/notifications_injection.dart';
import 'features/restaurants/restaurants_injection.dart';
import 'features/store_requests/store_requests_injection.dart';
import 'features/splash/splash_injection.dart';
import 'features/subscriptions/subscriptions_injection.dart';
import 'features/support/support_injection.dart';

/// Composition root.
///
/// Order matters: core is registered first because feature registrations
/// resolve core services. Within a feature the convention is
/// cubit -> use case -> repository -> data source.
abstract class ServiceLocator {
  static final GetIt instance = GetIt.instance;

  static Future<void> init() async {
    // Lets AppLocalizations be re-registered on locale changes instead of
    // throwing.
    instance.allowReassignment = true;

    // --- Core ---
    await _injectSharedPreferences();
    _injectSecureStorage();
    _injectEventBus();
    _injectAppInterceptors();
    _injectLogInterceptor();
    _injectDioConsumer();
    _injectLocation();
    _injectMaps();
    _injectDeliveryPoint();
    _injectMedia();
    _injectZone();
    _injectPush();
    _injectGuestSession();
    _injectSession();
    _injectRealtime();
    await _injectAppConfig();
    injectAppColors(AppColors.light);
    injectRoutesStackSingleton(<String>[]);
    _injectLocaleCubit();
    _injectThemeCubit();

    // --- Features ---
    await initSplashFeatureInjection();
    await initAuthFeatureInjection();
    await initAccountFeatureInjection();
    await initLoyaltyFeatureInjection();
    await initCatalogFeatureInjection();
    await initCartFeatureInjection();
    await initPaymentsFeatureInjection();
    await initCheckoutFeatureInjection();
    await initOrderTrackingFeatureInjection();
    await initOrderChatFeatureInjection();
    await initOrdersFeatureInjection();
    await initHomeFeatureInjection();
    await initParcelsFeatureInjection();
    await initC2cParcelsFeatureInjection();
    await initPharmacyFeatureInjection();
    await initStoreRequestsFeatureInjection();
    await initPromotionsFeatureInjection();
    await initRestaurantsFeatureInjection();
    await initSubscriptionsFeatureInjection();
    await initNotificationsFeatureInjection();
    await initSupportFeatureInjection();
    // Register new features here.
  }

  static Future<void> _injectSharedPreferences() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    instance.registerLazySingleton<AppSharedPreferences>(
      () => AppSharedPreferencesImpl(instance: prefs),
    );
  }

  static void _injectSecureStorage() {
    const AndroidOptions androidOptions = AndroidOptions(
      encryptedSharedPreferences: true,
    );
    const FlutterSecureStorage storage = FlutterSecureStorage(
      aOptions: androidOptions,
    );
    instance.registerLazySingleton<AppSecureStorage>(
      () => AppSecureStorageImpl(instance: storage),
    );
  }

  static void _injectLocaleCubit() =>
      instance.registerLazySingleton<LocaleCubit>(
        () => LocaleCubit(sharedPreferences: instance()),
      );

  static void _injectThemeCubit() => instance.registerLazySingleton<ThemeCubit>(
    () => ThemeCubit(sharedPreferences: instance()),
  );

  static void _injectDioConsumer() => instance
      .registerLazySingleton<DioConsumer>(() => DioConsumerImpl(client: Dio()));

  /// Device GPS — shared by checkout, pharmacy, browsing and parcels.
  static void _injectLocation() {
    instance.registerLazySingleton<DeviceLocationDataSource>(
      () => DeviceLocationDataSourceImpl(),
    );
    instance.registerLazySingleton<LocationRepository>(
      () => LocationRepositoryImpl(device: instance()),
    );
  }

  /// Place search, reverse geocoding and road routes — shared by the pin
  /// pickers and the tracking maps. The repository is a singleton so its
  /// route cache outlives a screen; the cubits are screen-scoped.
  static void _injectMaps() {
    instance.registerLazySingleton<MapsRemoteDataSource>(
      () => MapsRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<MapsRepository>(
      () => MapsRepositoryImpl(remote: instance()),
    );
    instance.registerFactory<PlaceSearchCubit>(
      () => PlaceSearchCubit(repository: instance()),
    );
    instance.registerFactory<RouteCubit>(
      () => RouteCubit(repository: instance()),
    );
  }

  /// The camera and gallery, for photos sent with a request.
  static void _injectMedia() {
    instance.registerLazySingleton<PhotoPickerDataSource>(
      () => PhotoPickerDataSourceImpl(),
    );
  }

  /// One-time delivery pins, checked per store — shared by checkout, the
  /// pharmacy request and store requests.
  static void _injectDeliveryPoint() {
    instance.registerLazySingleton<DeliveryPointRemoteDataSource>(
      () => DeliveryPointRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<DeliveryPointRepository>(
      () => DeliveryPointRepositoryImpl(remote: instance()),
    );
  }

  /// The delivery zone behind the `zoneId` header — shared by every
  /// shopping feature (catalog now; cart and orders next).
  static void _injectZone() {
    instance.registerLazySingleton<ZoneRemoteDataSource>(
      () => ZoneRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<ZoneRepositoryImpl>(
      () => ZoneRepositoryImpl(
        remote: instance(),
        location: instance(),
        preferences: instance(),
      ),
    );
    // One instance behind both: the location choice drives the zone.
    instance.registerLazySingleton<ZoneRepository>(
      () => instance<ZoneRepositoryImpl>(),
    );
    instance.registerLazySingleton<DeliveryLocationRepository>(
      () => instance<ZoneRepositoryImpl>(),
    );
    // App-wide: Home's location selector and the app's resume hook share it.
    instance.registerLazySingleton<DeliveryLocationCubit>(
      () => DeliveryLocationCubit(repository: instance()),
    );
  }

  /// FCM + local banners and the device-token API — shared by auth (logout
  /// unregisters) and notifications (registers, routes taps). Singletons:
  /// the repository owns the one foreground-push subscription.
  static void _injectPush() {
    instance.registerLazySingleton<LocalNotificationPresenter>(
      () => LocalNotificationPresenter(),
    );
    instance.registerLazySingleton<PushMessagingDataSource>(
      () => FirebasePushMessagingDataSource(presenter: instance()),
    );
    instance.registerLazySingleton<PushTokenRemoteDataSource>(
      () => PushTokenRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<PushRepository>(
      () => PushRepositoryImpl(
        messaging: instance(),
        remote: instance(),
        preferences: instance(),
      ),
    );
  }

  /// Guest cart/order credentials — used by the networking layer (via
  /// `GuestSessionInterceptor`) and by auth (the cart merge on sign-in).
  static void _injectGuestSession() {
    instance.registerLazySingleton<GuestSessionRemoteDataSource>(
      () => GuestSessionRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<GuestSessionLocalDataSource>(
      () => GuestSessionLocalDataSourceImpl(
        storage: instance<AppSecureStorage>().instance,
      ),
    );
    instance.registerLazySingleton<GuestSessionManager>(
      () => GuestSessionManagerImpl(
        remote: instance(),
        local: instance(),
        fcmToken: () => instance<PushMessagingDataSource>().getToken(),
      ),
    );
  }

  /// Signed in / guest / signed out — read by splash, the shell and every
  /// sign-in gate, so one app-wide cubit.
  static void _injectSession() {
    instance.registerLazySingleton<SessionRepository>(
      () => SessionRepositoryImpl(
        secureStorage: instance(),
        sharedPreferences: instance(),
      ),
    );
    instance.registerLazySingleton<SessionCubit>(
      () => SessionCubit(repository: instance()),
    );
  }

  /// The Pusher-protocol socket — shared by notifications, orders and order
  /// tracking. A singleton, so there's one socket per session. Without the
  /// `PUSHER_*` values in `.env` the socket stays off and the app runs on
  /// REST and polling alone.
  static void _injectRealtime() {
    instance.registerLazySingleton<RealtimeSocketDataSource>(
      () => PusherSocketDataSource(
        config: AppEnv.isRealtimeConfigured
            ? RealtimeSocketConfig(
                scheme: AppEnv.pusherScheme,
                host: AppEnv.pusherHost,
                port: AppEnv.pusherPort,
                appKey: AppEnv.pusherAppKey,
              )
            : null,
        consumer: instance(),
      ),
    );
    instance.registerLazySingleton<RealtimeRepository>(
      () => RealtimeRepositoryImpl(
        socket: instance(),
        customerId: customerIdFromProfile(instance()),
      ),
    );
  }

  /// `GET /config/customer` and the build it's checked against — the splash
  /// gate today; support and legal screens read the same config.
  static Future<void> _injectAppConfig() async {
    final PackageInfo info = await PackageInfo.fromPlatform();
    instance.registerSingleton<InstalledApp>(
      InstalledApp(
        version: AppVersion.tryParse(info.version),
        platform: Platform.isAndroid
            ? AppPlatform.android
            : Platform.isIOS
            ? AppPlatform.ios
            : AppPlatform.other,
      ),
    );
    instance.registerLazySingleton<AppConfigRemoteDataSource>(
      () => AppConfigRemoteDataSourceImpl(consumer: instance()),
    );
    instance.registerLazySingleton<AppConfigRepository>(
      () => AppConfigRepositoryImpl(remote: instance()),
    );
  }

  static void _injectEventBus() =>
      instance.registerLazySingleton<AuthEventBus>(() => AuthEventBus.instance);

  static void _injectAppInterceptors() =>
      instance.registerLazySingleton<AppInterceptors>(() => AppInterceptors());

  static void _injectLogInterceptor() =>
      instance.registerLazySingleton<LogInterceptor>(
        () => LogInterceptor(
          request: true,
          requestBody: true,
          requestHeader: true,
          responseBody: true,
          responseHeader: false,
          error: true,
        ),
      );

  /// Backs the context-free [colors] getter. The app is light-only, so this
  /// is registered once at init and never changes.
  static void injectAppColors(AppColors appColors) =>
      instance.registerSingleton<AppColors>(appColors);

  /// Called from `AppLocalizationsDelegate.load` so the `'key'.tr` extension
  /// works without a BuildContext.
  static void injectAppLocalizations(AppLocalizations appLocalizations) =>
      instance.registerSingleton<AppLocalizations>(appLocalizations);

  static void injectRoutesStackSingleton(List<String> routes) =>
      instance.registerLazySingleton<List<String>>(
        () => routes,
        instanceName: 'routesStack',
      );
}

// --- Global accessors ---------------------------------------------------

AppSharedPreferences get sharedPreferences =>
    ServiceLocator.instance<AppSharedPreferences>();

AppSecureStorage get secureStorage =>
    ServiceLocator.instance<AppSecureStorage>();

DioConsumer get dioConsumer => ServiceLocator.instance<DioConsumer>();

AuthEventBus get eventBus => ServiceLocator.instance<AuthEventBus>();

AppInterceptors get appInterceptors =>
    ServiceLocator.instance<AppInterceptors>();

LogInterceptor get logInterceptor => ServiceLocator.instance<LogInterceptor>();

AppColors get colors => ServiceLocator.instance<AppColors>();

AppLocalizations get appLocalizations =>
    ServiceLocator.instance<AppLocalizations>();

LocaleCubit get localeCubit => ServiceLocator.instance<LocaleCubit>();

ThemeCubit get themeCubit => ServiceLocator.instance<ThemeCubit>();

SessionCubit get sessionCubit => ServiceLocator.instance<SessionCubit>();

GuestSessionManager get guestSessionManager =>
    ServiceLocator.instance<GuestSessionManager>();

List<String> get routesStack =>
    ServiceLocator.instance<List<String>>(instanceName: 'routesStack');
