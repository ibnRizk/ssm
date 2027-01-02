import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../core/maps/route_cubit.dart';
import '../../core/session/session_cubit.dart';
import '../../core/session/session_state.dart';
import '../../core/utils/values/strings.dart';
import '../../core/widgets/slider_photo.dart';
import '../../features/account/presentation/cubit/delete_account_cubit.dart';
import '../../features/account/presentation/cubit/edit_profile_cubit.dart';
import '../../features/account/presentation/cubit/profile_cubit.dart';
import '../../features/account/presentation/screens/account_screen.dart';
import '../../features/account/presentation/screens/edit_profile_screen.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/forgot_password_cubit.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/cart/presentation/cubit/cart_cubit.dart';
import '../../features/cart/presentation/screens/cart_screen.dart';
import '../../features/catalog/domain/entities/catalog_category.dart';
import '../../features/catalog/domain/entities/store.dart';
import '../../features/checkout/presentation/cubit/checkout_cubit.dart';
import '../../features/checkout/presentation/screens/order_confirmation_screen.dart';
import '../../features/home/presentation/cubit/home_cubit.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/loyalty/presentation/cubit/loyalty_cubit.dart';
import '../../features/loyalty/presentation/screens/loyalty_screen.dart';
import '../../features/order_tracking/presentation/cubit/order_tracking_cubit.dart';
import '../../features/order_chat/presentation/cubit/order_chat_cubit.dart';
import '../../features/order_chat/presentation/cubit/order_chat_images_cubit.dart';
import '../../features/order_chat/presentation/screens/order_chat_screen.dart';
import '../../features/order_tracking/presentation/screens/order_tracking_screen.dart';
import '../../features/notifications/presentation/cubit/notification_hub_cubit.dart';
import '../../features/notifications/presentation/cubit/notifications_cubit.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/notifications/presentation/widgets/notification_hub_listener.dart';
import '../../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../../features/orders/presentation/cubit/orders_cubit.dart';
import '../../features/orders/presentation/cubit/reorder_cubit.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/c2c_parcels/presentation/cubit/c2c_parcel_tracking_cubit.dart';
import '../../features/c2c_parcels/presentation/cubit/c2c_parcels_list_cubit.dart';
import '../../features/c2c_parcels/presentation/cubit/create_parcel_cubit.dart';
import '../../features/c2c_parcels/presentation/cubit/send_parcel_cubit.dart';
import '../../features/c2c_parcels/presentation/screens/c2c_parcel_tracking_screen.dart';
import '../../features/c2c_parcels/presentation/screens/c2c_parcels_screen.dart';
import '../../features/c2c_parcels/presentation/screens/create_parcel_screen.dart';
import '../../features/c2c_parcels/presentation/screens/send_parcel_screen.dart';
import '../../features/c2c_parcels/domain/entities/c2c_parcel.dart';
import '../../features/parcels/presentation/cubit/parcels_cubit.dart';
import '../../features/parcels/presentation/screens/parcel_detail_screen.dart';
import '../../features/parcels/presentation/screens/parcels_screen.dart';
import '../../features/parcels/domain/entities/parcel.dart';
import '../../features/payments/domain/entities/online_payment.dart';
import '../../features/payments/presentation/cubit/payment_availability_cubit.dart';
import '../../features/payments/presentation/cubit/payment_cubit.dart';
import '../../features/payments/presentation/screens/payment_screen.dart';
import '../../features/pharmacy/presentation/cubit/pharmacy_order_cubit.dart';
import '../../features/pharmacy/presentation/screens/pharmacy_order_screen.dart';
import '../../features/pharmacy/presentation/cubit/pharmacy_request_cubit.dart';
import '../../features/pharmacy/presentation/screens/pharmacy_request_screen.dart';
import '../../features/promotions/presentation/cubit/promotions_cubit.dart';
import '../../features/restaurants/presentation/cubit/store_details_cubit.dart';
import '../../features/restaurants/presentation/cubit/stores_cubit.dart';
import '../../features/restaurants/presentation/screens/restaurant_details_screen.dart';
import '../../features/restaurants/presentation/screens/restaurants_screen.dart';
import '../../features/splash/presentation/cubit/splash_cubit.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import '../../features/subscriptions/presentation/cubit/subscriptions_cubit.dart';
import '../../features/subscriptions/presentation/screens/subscriptions_screen.dart';
import '../../features/store_requests/presentation/cubit/store_request_cubit.dart';
import '../../features/store_requests/presentation/cubit/store_request_form_cubit.dart';
import '../../features/store_requests/presentation/cubit/store_requests_list_cubit.dart';
import '../../features/store_requests/presentation/screens/store_request_form_screen.dart';
import '../../features/store_requests/presentation/screens/store_request_screen.dart';
import '../../features/store_requests/presentation/screens/store_requests_screen.dart';
import '../../features/support/presentation/cubit/support_cubit.dart';
import '../../features/support/presentation/screens/support_screen.dart';
import '../../injection_container.dart';
import 'main_scaffold.dart';
import 'navigator_observer.dart';

abstract class AppRoutes {
  // --- Paths (for context.go / context.push) ---
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String home = '/home';
  static const String orders = '/orders';
  static const String parcels = '/parcels';
  static const String parcelDetail = '/parcels/:parcelId';
  static String parcelDetailPath(int parcelId) =>
      '/parcels/$parcelId';
  static const String sendParcel = '/send-parcel';
  static const String createParcel = '/send-parcel/details';
  static const String c2cParcels = '/c2c-parcels';
  static const String c2cParcel = '/c2c-parcel/:parcelId';
  static String c2cParcelPath(int parcelId) =>
      '/c2c-parcel/$parcelId';
  static const String subscriptions = '/subscriptions';
  static const String profile = '/profile';
  static const String photoViewer = '/photo-viewer';
  static const String storeDetails =
      '/store-details/:storeId';
  static String storeDetailsPath(int storeId) =>
      '/store-details/$storeId';
  static const String cart = '/cart';
  static const String orderConfirmation =
      '/order-confirmation';
  static const String orderTracking =
      '/order-tracking/:orderId';
  static String orderTrackingPath(int orderId) =>
      '/order-tracking/$orderId';

  /// Online payment; the `PaymentRequest` travels as `extra`. Open it with
  /// `openPayment`.
  static const String payment = '/payment';

  /// The order's chat with its store.
  static const String orderChat = '/order-chat/:orderId';
  static String orderChatPath(int orderId) => '/order-chat/$orderId';
  static const String loyalty = '/loyalty';
  static const String restaurants = '/home/restaurants';
  static String categoryStoresPath(int categoryId) =>
      '/home/categories/$categoryId';
  static const String pharmacyOrder = '/home/pharmacy';
  static const String pharmacyRequest = '/pharmacy-request/:requestId';
  static String pharmacyRequestPath(int requestId) =>
      '/pharmacy-request/$requestId';

  /// The request form for a store whose category takes requests; the
  /// [Store] travels as `extra`.
  static const String newStoreRequest = '/store-request-new';
  static const String storeRequest = '/store-request/:requestId';
  static String storeRequestPath(int requestId) =>
      '/store-request/$requestId';

  /// "My requests" — the customer's store requests.
  static const String storeRequests = '/store-requests';
  static const String editProfile = '/edit-profile';
  static const String helpSupport = '/help-support';
  static const String notifications = '/notifications';

  // --- Names (for context.goNamed / context.pushNamed) ---
  static const String splashName = 'splash';
  static const String onboardingName = 'onboarding';
  static const String loginName = 'login';
  static const String registerName = 'register';
  static const String forgotPasswordName = 'forgotPassword';
  static const String homeName = 'home';
  static const String ordersName = 'orders';
  static const String parcelsName = 'parcels';
  static const String parcelDetailName = 'parcelDetail';
  static const String sendParcelName = 'sendParcel';
  static const String createParcelName = 'createParcel';
  static const String c2cParcelsName = 'c2cParcels';
  static const String c2cParcelName = 'c2cParcel';
  static const String subscriptionsName = 'subscriptions';
  static const String profileName = 'profile';
  static const String photoViewerName = 'photoViewer';
  static const String storeDetailsName = 'storeDetails';
  static const String cartName = 'cart';
  static const String orderConfirmationName =
      'orderConfirmation';
  static const String orderTrackingName = 'orderTracking';
  static const String orderChatName = 'orderChat';
  static const String loyaltyName = 'loyalty';
  static const String restaurantsName = 'restaurants';
  static const String categoryStoresName = 'categoryStores';
  static const String pharmacyOrderName = 'pharmacyOrder';
  static const String pharmacyRequestName = 'pharmacyRequest';
  static const String newStoreRequestName = 'newStoreRequest';
  static const String storeRequestName = 'storeRequest';
  static const String storeRequestsName = 'storeRequests';
  static const String editProfileName = 'editProfile';
  static const String helpSupportName = 'helpSupport';
  static const String notificationsName = 'notifications';

  static final GoRouter router = GoRouter(
    initialLocation: splash,
    observers: <NavigatorObserver>[AppNavigatorObserver()],
    debugLogDiagnostics: true,
    routes: <RouteBase>[
      GoRoute(
        path: splash,
        name: splashName,
        // Started by the screen, which knows how long its animation runs.
        builder: (_, __) => BlocProvider<SplashCubit>(
          create: (_) =>
              ServiceLocator.instance<SplashCubit>(),
          child: const SplashScreen(),
        ),
      ),
      // First launch only; ends on Home as a guest (see SplashScreen).
      GoRoute(
        path: onboarding,
        name: onboardingName,
        builder: (_, __) => const OnboardingScreen(),
      ),
      GoRoute(
        path: login,
        name: loginName,
        builder: (_, __) => BlocProvider<AuthCubit>(
          create: (_) =>
              ServiceLocator.instance<AuthCubit>(),
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: register,
        name: registerName,
        builder: (_, __) => BlocProvider<AuthCubit>(
          create: (_) =>
              ServiceLocator.instance<AuthCubit>(),
          child: const RegisterScreen(),
        ),
      ),
      // Pushed from Login; all three steps live in this one route so they
      // share the cubit holding the phone and verified code.
      GoRoute(
        path: forgotPassword,
        name: forgotPasswordName,
        builder: (_, __) =>
            BlocProvider<ForgotPasswordCubit>(
              create: (_) =>
                  ServiceLocator.instance<
                    ForgotPasswordCubit
                  >(),
              child: const ForgotPasswordScreen(),
            ),
      ),

      // Bottom-nav shell — each branch below keeps its own navigation stack
      // (see MainScaffold). Push further screens *inside* a tab (e.g. order
      // details) as children of that branch's GoRoute; routes outside the
      // shell — auth, full-screen flows — belong at the top level, like
      // `photoViewer` below.
      //
      // The shell is also the signed-in session's boundary: its
      // NotificationHubCubit registers push, connects realtime and keeps the
      // unread badge for exactly as long as the shell is mounted. The
      // provider sits at a fixed spot in the tree, so it's created once and
      // survives tab switches and pushed routes.
      //
      // Guests browse the shell too, but the hub's calls all need a bearer
      // token — it starts only once a customer is signed in, including a
      // guest who signs in from a gate without leaving the shell.
      StatefulShellRoute.indexedStack(
        builder: (_, __, StatefulNavigationShell shell) =>
            BlocProvider<NotificationHubCubit>(
              create: (BuildContext context) {
                final NotificationHubCubit hub =
                    ServiceLocator.instance<NotificationHubCubit>();
                if (context.read<SessionCubit>().state.isSignedIn) {
                  hub.start();
                }
                return hub;
              },
              child: BlocListener<SessionCubit, SessionState>(
                listenWhen: (SessionState previous, SessionState current) =>
                    !previous.isSignedIn && current.isSignedIn,
                listener: (BuildContext context, _) =>
                    context.read<NotificationHubCubit>().start(),
                child: NotificationHubListener(
                  child: MainScaffold(navigationShell: shell),
                ),
              ),
            ),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: home,
                name: homeName,
                builder: (_, __) => MultiBlocProvider(
                  providers: <BlocProvider<dynamic>>[
                    BlocProvider<HomeCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              HomeCubit
                            >()
                            ..load(),
                    ),
                    BlocProvider<PromotionsCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              PromotionsCubit
                            >()
                            ..load(),
                    ),
                    // Lazy: created — and loaded, by HomeParcelsView — only
                    // once the "send parcels" side is first opened.
                    BlocProvider<C2cParcelsListCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                            C2cParcelsListCubit
                          >(param1: C2cParcelBox.sent),
                    ),
                  ],
                  child: const HomeScreen(),
                ),
                routes: <RouteBase>[
                  // Relative to `home` — these stay inside its branch, so
                  // MainScaffold's bottom nav stays visible, unlike
                  // `storeDetails` below.
                  GoRoute(
                    path: 'restaurants',
                    name: restaurantsName,
                    builder: (_, __) =>
                        BlocProvider<StoresCubit>(
                          create: (_) =>
                              ServiceLocator.instance<
                                  StoresCubit
                                >()
                                ..load(),
                          child: const RestaurantsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'categories/:categoryId',
                    name: categoryStoresName,
                    builder: (_, GoRouterState state) {
                      final int? categoryId = int.tryParse(
                        state.pathParameters['categoryId'] ??
                            '',
                      );
                      if (categoryId == null) {
                        return Center(
                          child: Text(
                            'No route found for ${state.uri}',
                          ),
                        );
                      }
                      // The tapped category, for the title; absent when the
                      // route is reached any other way.
                      final CatalogCategory? category =
                          state.extra is CatalogCategory
                          ? state.extra as CatalogCategory
                          : null;
                      return BlocProvider<StoresCubit>(
                        create: (_) =>
                            ServiceLocator.instance<
                                StoresCubit
                              >(param1: categoryId)
                              ..load(),
                        child: RestaurantsScreen(
                          category: category,
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: 'pharmacy',
                    name: pharmacyOrderName,
                    // `extra`: the pharmacy tapped (a [Store]), chosen
                    // up front; absent, any pharmacy will do.
                    builder: (_, GoRouterState state) {
                      final Object? store = state.extra;
                      return BlocProvider<PharmacyOrderCubit>(
                        create: (_) {
                          final PharmacyOrderCubit cubit =
                              ServiceLocator.instance<
                                  PharmacyOrderCubit
                                >()
                                ..loadOptions()
                                ..useCurrentLocation();
                          if (store is Store) {
                            cubit.selectPharmacy(store);
                          }
                          return cubit;
                        },
                        child: const PharmacyOrderScreen(),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: orders,
                name: ordersName,
                builder: (_, __) => MultiBlocProvider(
                  providers: [
                    BlocProvider<OrdersCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              OrdersCubit
                            >()
                            ..load(),
                    ),
                    BlocProvider<ReorderCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                            ReorderCubit
                          >(),
                    ),
                    BlocProvider<ProfileCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              ProfileCubit
                            >()
                            ..load(),
                    ),
                  ],
                  child: const OrdersScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: parcels,
                name: parcelsName,
                builder: (_, __) =>
                    BlocProvider<ParcelsCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              ParcelsCubit
                            >()
                            ..fetchParcels(),
                      child: const ParcelsScreen(),
                    ),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':parcelId',
                    name: parcelDetailName,
                    builder: (_, GoRouterState state) {
                      final int? id = int.tryParse(
                        state.pathParameters['parcelId'] ??
                            '',
                      );
                      if (id == null) {
                        return Center(
                          child: Text(
                            'No route found for ${state.uri}',
                          ),
                        );
                      }
                      // GoRouter child routes don't share the parent route's
                      // BlocProvider. We give the detail screen its own
                      // ParcelsCubit so BlocBuilder never throws
                      // ProviderNotFoundException.
                      //
                      // The caller may pass the already-loaded Parcel via
                      // state.extra for instant display while the cubit
                      // finishes its first fetch.
                      final Parcel? initialParcel =
                          state.extra is Parcel
                          ? state.extra as Parcel
                          : null;
                      return BlocProvider<ParcelsCubit>(
                        create: (_) =>
                            ServiceLocator.instance<
                                ParcelsCubit
                              >()
                              ..fetchParcels(),
                        child: ParcelDetailScreen(
                          parcelId: id,
                          initialParcel: initialParcel,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: subscriptions,
                name: subscriptionsName,
                builder: (_, __) =>
                    MultiBlocProvider(
                      providers: <BlocProvider<dynamic>>[
                        BlocProvider<SubscriptionsCubit>(
                          create: (_) =>
                              ServiceLocator.instance<SubscriptionsCubit>()
                                ..load(),
                        ),
                        _paymentAvailability(),
                      ],
                      child: const SubscriptionsScreen(),
                    ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: profile,
                name: profileName,
                // ProfileCubit feeds the card and loyalty row; AuthCubit hosts
                // the logout action — see `AccountLogoutButton`.
                builder: (_, __) => MultiBlocProvider(
                  providers: [
                    BlocProvider<ProfileCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                              ProfileCubit
                            >()
                            ..load(),
                    ),
                    BlocProvider<AuthCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                            AuthCubit
                          >(),
                    ),
                    BlocProvider<DeleteAccountCubit>(
                      create: (_) =>
                          ServiceLocator.instance<
                            DeleteAccountCubit
                          >(),
                    ),
                  ],
                  child: const AccountScreen(),
                ),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: photoViewer,
        name: photoViewerName,
        builder: (_, GoRouterState state) {
          final Map<String, dynamic> args =
              (state.extra as Map<String, dynamic>?) ??
              <String, dynamic>{};
          return SliderPhotoScreen(
            imagesFiles: args['imagesFiles'],
            images: args['images'],
            path: args['path'],
            imageIndex: args['imageIndex'] ?? 0,
          );
        },
      ),

      // Outside the shell on purpose: an inner "detail" screen must never
      // show the bottom navigation bar, and only top-level routes (siblings
      // of the shell, not branches inside it) skip MainScaffold.
      GoRoute(
        path: storeDetails,
        name: storeDetailsName,
        builder: (_, GoRouterState state) {
          final int? storeId = int.tryParse(
            state.pathParameters['storeId'] ?? '',
          );
          if (storeId == null) {
            return Scaffold(
              body: Center(
                child: Text(
                  'No route found for ${state.uri}',
                ),
              ),
            );
          }
          // The tapped list entry, so the header shows before the details
          // load; absent when the route is reached any other way.
          final Store? preview = state.extra is Store
              ? state.extra as Store
              : null;
          return MultiBlocProvider(
            providers: [
              BlocProvider<StoreDetailsCubit>(
                create: (_) =>
                    ServiceLocator.instance<
                        StoreDetailsCubit
                      >(param1: storeId, param2: preview)
                      ..load(),
              ),
              BlocProvider<CartCubit>(
                create: (_) =>
                    ServiceLocator.instance<CartCubit>()
                      ..load(),
              ),
            ],
            child: const RestaurantDetailsScreen(),
          );
        },
      ),

      // Outside the shell for the same reason as `storeDetails` above: a
      // pushed inner screen, so no bottom navigation bar here even though
      // the design mock happened to include one.
      GoRoute(
        path: cart,
        name: cartName,
        builder: (_, GoRouterState state) =>
            _cartScope(state.extra, const CartScreen()),
      ),

      // Outside the shell for the same reason as `cart` above: a pushed
      // checkout screen, so no bottom navigation bar here even though the
      // design mock happened to include one (with a fake "confirm" tab).
      GoRoute(
        path: orderConfirmation,
        name: orderConfirmationName,
        builder: (_, GoRouterState state) => _cartScope(
          state.extra,
          MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              // The screen hands over the cart; locating starts with it.
              BlocProvider<CheckoutCubit>(
                create: (_) => ServiceLocator.instance<CheckoutCubit>(),
              ),
              _paymentAvailability(),
            ],
            child: const OrderConfirmationScreen(),
          ),
        ),
      ),

      // Online payment — pushed from checkout, a store's quote, a new
      // parcel, a subscription, or "Pay now" on tracking. Reached any other
      // way there's nothing to pay for.
      GoRoute(
        path: payment,
        redirect: (_, GoRouterState state) =>
            state.extra is PaymentRequest ? null : home,
        builder: (_, GoRouterState state) => BlocProvider<PaymentCubit>(
          create: (_) => ServiceLocator.instance<PaymentCubit>(
            param1: state.extra! as PaymentRequest,
          )..start(),
          child: const PaymentScreen(),
        ),
      ),

      // Outside the shell for the same reason as `orderConfirmation` above:
      // a pushed tracking screen, so no bottom navigation bar here even
      // though the design mock included one (with a fake "tracking" tab).
      GoRoute(
        path: orderTracking,
        name: orderTrackingName,
        builder: (_, GoRouterState state) {
          final int? orderId = int.tryParse(
            state.pathParameters['orderId'] ?? '',
          );
          if (orderId == null) {
            return Scaffold(
              body: Center(
                child: Text(
                  'No route found for ${state.uri}',
                ),
              ),
            );
          }
          return MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<OrderTrackingCubit>(
                create: (_) =>
                    ServiceLocator.instance<OrderTrackingCubit>(
                      param1: orderId,
                    )..load(),
              ),
              // The map's road route, one fetch per delivery leg.
              BlocProvider<RouteCubit>(
                create: (_) => ServiceLocator.instance<RouteCubit>(),
              ),
            ],
            child: const OrderTrackingScreen(),
          );
        },
      ),

      // Pushed from the tracking screen, or by a message notification.
      GoRoute(
        path: orderChat,
        name: orderChatName,
        builder: (_, GoRouterState state) {
          final int? orderId = int.tryParse(
            state.pathParameters['orderId'] ?? '',
          );
          if (orderId == null) {
            return Scaffold(
              body: Center(child: Text('No route found for ${state.uri}')),
            );
          }
          return MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<OrderChatCubit>(
                create: (_) =>
                    ServiceLocator.instance<OrderChatCubit>(param1: orderId)
                      ..load(),
              ),
              BlocProvider<OrderChatImagesCubit>(
                create: (_) => ServiceLocator.instance<OrderChatImagesCubit>(
                  param1: orderId,
                ),
              ),
            ],
            child: const OrderChatScreen(),
          );
        },
      ),

      // Outside the shell for the same reason as `orderTracking` above: a
      // pushed inner screen, so no bottom navigation bar here.
      //
      // Linked from the Account tab's "نقاط الولاء" settings row via
      // `context.push(AppRoutes.loyalty)`.
      GoRoute(
        path: loyalty,
        name: loyaltyName,
        builder: (_, __) => BlocProvider<LoyaltyCubit>(
          create: (_) =>
              ServiceLocator.instance<LoyaltyCubit>()
                ..load(),
          child: const LoyaltyScreen(),
        ),
      ),

      // Door-to-door parcels — pushed from Home's banner or the Parcels
      // tab, outside the shell like `loyalty`.
      GoRoute(
        path: sendParcel,
        name: sendParcelName,
        builder: (_, __) => BlocProvider<SendParcelCubit>(
          create: (_) =>
              ServiceLocator.instance<SendParcelCubit>()..loadCategories(),
          child: const SendParcelScreen(),
        ),
      ),
      // The details step; needs the accepted quote from `sendParcel`.
      // Reached any other way, there's no price to book — back to step one.
      GoRoute(
        path: createParcel,
        name: createParcelName,
        redirect: (_, GoRouterState state) =>
            state.extra is CreateParcelArgs
            ? null
            : sendParcel,
        builder: (_, GoRouterState state) =>
            MultiBlocProvider(
              providers: <BlocProvider<dynamic>>[
                BlocProvider<CreateParcelCubit>(
                  create: (_) =>
                      ServiceLocator.instance<CreateParcelCubit>(
                        param1: state.extra! as CreateParcelArgs,
                      ),
                ),
                _paymentAvailability(),
              ],
              child: const CreateParcelScreen(),
            ),
      ),
      GoRoute(
        path: c2cParcels,
        name: c2cParcelsName,
        builder: (_, __) => C2cParcelsScreen(
          createList: (C2cParcelBox box) =>
              ServiceLocator.instance<C2cParcelsListCubit>(
                param1: box,
              ),
        ),
      ),
      // Top level rather than under `c2cParcels`, so opening a parcel from
      // a push or the create flow doesn't stack the list beneath it.
      GoRoute(
        path: c2cParcel,
        name: c2cParcelName,
        builder: (_, GoRouterState state) {
          final int? parcelId = int.tryParse(
            state.pathParameters['parcelId'] ?? '',
          );
          if (parcelId == null) {
            return Scaffold(
              body: Center(
                child: Text(
                  'No route found for ${state.uri}',
                ),
              ),
            );
          }
          return MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<C2cParcelTrackingCubit>(
                create: (_) =>
                    ServiceLocator.instance<
                        C2cParcelTrackingCubit
                      >(param1: parcelId)
                      ..load(),
              ),
              // The map's road route, one fetch per trip leg.
              BlocProvider<RouteCubit>(
                create: (_) => ServiceLocator.instance<RouteCubit>(),
              ),
            ],
            child: const C2cParcelTrackingScreen(),
          );
        },
      ),

      // One sent pharmacy request — from "My Orders" or a notification.
      // Top level, like `orderTracking`, so it opens over any tab.
      GoRoute(
        path: pharmacyRequest,
        name: pharmacyRequestName,
        builder: (_, GoRouterState state) {
          final int? requestId = int.tryParse(
            state.pathParameters['requestId'] ?? '',
          );
          if (requestId == null) {
            return Scaffold(
              body: Center(
                child: Text(
                  'No route found for ${state.uri}',
                ),
              ),
            );
          }
          return BlocProvider<PharmacyRequestCubit>(
            create: (_) =>
                ServiceLocator.instance<PharmacyRequestCubit>(
                  param1: requestId,
                )..load(),
            child: const PharmacyRequestScreen(),
          );
        },
      ),

      // A request to a store whose category takes requests. Top level, like
      // `storeDetails`; reached from a store list with the store as `extra`.
      GoRoute(
        path: newStoreRequest,
        name: newStoreRequestName,
        builder: (_, GoRouterState state) {
          final Object? store = state.extra;
          if (store is! Store) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(
                child: Text(Strings.storeRequestMissingStore),
              ),
            );
          }
          return BlocProvider<StoreRequestFormCubit>(
            create: (_) =>
                ServiceLocator.instance<StoreRequestFormCubit>(
                  param1: store,
                )..useCurrentLocation(),
            child: const StoreRequestFormScreen(),
          );
        },
      ),

      // One sent store request — from "My Orders", a notification or the
      // sent dialog. Top level, so it opens over any tab.
      GoRoute(
        path: storeRequest,
        name: storeRequestName,
        builder: (_, GoRouterState state) {
          final int? requestId = int.tryParse(
            state.pathParameters['requestId'] ?? '',
          );
          if (requestId == null) {
            return Scaffold(
              body: Center(
                child: Text(
                  'No route found for ${state.uri}',
                ),
              ),
            );
          }
          return MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<StoreRequestCubit>(
                create: (_) =>
                    ServiceLocator.instance<StoreRequestCubit>(
                      param1: requestId,
                    )..load(),
              ),
              _paymentAvailability(),
            ],
            child: const StoreRequestScreen(),
          );
        },
      ),

      // "My requests" — from "My Orders". Top level; a row pushes the
      // request above it.
      GoRoute(
        path: storeRequests,
        name: storeRequestsName,
        builder: (_, __) => BlocProvider<StoreRequestsListCubit>(
          create: (_) =>
              ServiceLocator.instance<StoreRequestsListCubit>()..load(),
          child: const StoreRequestsScreen(),
        ),
      ),

      // Pushed from the Account tab, outside the shell like `loyalty`.
      GoRoute(
        path: editProfile,
        name: editProfileName,
        builder: (_, GoRouterState state) {
          // The Account tab hands over its own ProfileCubit (see
          // `AccountProfileSection`) so a save updates the card behind this
          // screen. Reached any other way, it loads a fresh one.
          final ProfileCubit? profileCubit =
              state.extra as ProfileCubit?;
          return MultiBlocProvider(
            providers: [
              if (profileCubit != null)
                BlocProvider<ProfileCubit>.value(
                  value: profileCubit,
                )
              else
                BlocProvider<ProfileCubit>(
                  create: (_) =>
                      ServiceLocator.instance<
                          ProfileCubit
                        >()
                        ..load(),
                ),
              BlocProvider<EditProfileCubit>(
                create: (_) =>
                    ServiceLocator.instance<
                      EditProfileCubit
                    >(),
              ),
            ],
            child: const EditProfileScreen(),
          );
        },
      ),
      // Pushed from the bell in the home header, outside the shell like
      // `loyalty`. Also opened by a tapped push that points nowhere more
      // specific.
      GoRoute(
        path: notifications,
        name: notificationsName,
        builder: (_, __) =>
            BlocProvider<NotificationsCubit>(
              create: (_) =>
                  ServiceLocator.instance<
                      NotificationsCubit
                    >()
                    ..load(),
              child: const NotificationsScreen(),
            ),
      ),
      // Pushed from the Account tab; public, so guests reach it too.
      GoRoute(
        path: helpSupport,
        name: helpSupportName,
        builder: (_, __) => BlocProvider<SupportCubit>(
          create: (_) =>
              ServiceLocator.instance<SupportCubit>()..load(),
          child: const SupportScreen(),
        ),
      ),
    ],
    errorBuilder: (_, GoRouterState state) => Scaffold(
      body: Center(
        child: Text('No route found for ${state.uri}'),
      ),
    ),
  );

  /// Cart and Checkout share the [CartCubit] the pushing screen hands over
  /// through `extra`, so they show — and change — the same cart. Reached
  /// any other way, they get (and close) a fresh one that loads the cart.
  static Widget _cartScope(Object? extra, Widget child) =>
      extra is CartCubit
      ? BlocProvider<CartCubit>.value(
          value: extra,
          child: child,
        )
      : BlocProvider<CartCubit>(
          create: (_) =>
              ServiceLocator.instance<CartCubit>()..load(),
          child: child,
        );

  /// For a screen that offers "Pay online" next to cash.
  static BlocProvider<PaymentAvailabilityCubit> _paymentAvailability() =>
      BlocProvider<PaymentAvailabilityCubit>(
        create: (_) =>
            ServiceLocator.instance<PaymentAvailabilityCubit>()..load(),
      );

  static String get currentRoute =>
      routesStack.isEmpty ? splash : routesStack.last;

  static void pushRouteToRoutesStack(String route) =>
      routesStack.add(route);

  static void popRouteFromRoutesStack() {
    if (routesStack.isNotEmpty) routesStack.removeLast();
  }
}
