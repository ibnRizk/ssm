import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'config/env/app_env.dart';
import 'config/locale/app_localizations_setup.dart';
import 'config/locale/locale_cubit.dart';
import 'config/routes/app_routes.dart';
import 'core/session/session_cubit.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_cubit.dart';
import 'core/location/delivery_location_cubit.dart';
import 'features/order_chat/presentation/cubit/order_chat_unread_cubit.dart';
import 'injection_container.dart';

/// Set this to your Figma frame size. Every `.w/.h/.sp/.r` is relative to it.
const Size kDesignSize = Size(390, 844);

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  StreamSubscription<void>? _unauthorizedSub;

  final DeliveryLocationCubit _deliveryLocation =
      ServiceLocator.instance<DeliveryLocationCubit>();

  final OrderChatUnreadCubit _chatUnread =
      ServiceLocator.instance<OrderChatUnreadCubit>();

  /// Back in the foreground, the catalog may need to follow the customer.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _deliveryLocation.appResumed);
    // A 401 on a request that carried the bearer token (an expired session)
    // lands here: clear the session and continue as a guest.
    _unauthorizedSub = eventBus.unauthorizedStream.listen((_) async {
      await secureStorage.clearAll();
      await sessionCubit.refresh();
      // Guest by default: Home as a guest, via the splash so the shell (and
      // the expired session's tabs) is torn down first.
      AppRoutes.router.go(AppRoutes.splash);
    });
  }

  @override
  void dispose() {
    _unauthorizedSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: kDesignSize,
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, __) {
        return MultiBlocProvider(
          providers: [
            BlocProvider<LocaleCubit>.value(value: localeCubit),
            BlocProvider<ThemeCubit>.value(value: themeCubit),
            // Above the router so every route — and every sheet — can gate
            // on it (see `ensureSignedIn`).
            BlocProvider<SessionCubit>.value(value: sessionCubit),
            // Home's location selector and its error states read it.
            BlocProvider<DeliveryLocationCubit>.value(value: _deliveryLocation),
            // Counts chat messages wherever the customer is in the app.
            BlocProvider<OrderChatUnreadCubit>.value(value: _chatUnread),
          ],
          child: BlocBuilder<LocaleCubit, Locale?>(
            builder: (BuildContext context, Locale? locale) {
              return BlocBuilder<ThemeCubit, ThemeMode>(
                builder: (BuildContext context, ThemeMode themeMode) {
                  return MaterialApp.router(
                    // `'key'.tr` reads a global singleton, not `context` — plain
                    // const widgets deep in the tree won't re-run `build()` just
                    // because `locale` changed above them. Keying on the locale
                    // forces Flutter to remount the whole visual subtree so text
                    // actually refreshes; `AppRoutes.router` is a singleton, so
                    // navigation position survives the remount.
                    key: ValueKey<Locale?>(locale),
                    title: AppEnv.appName,
                    debugShowCheckedModeBanner: false,
                    theme: appTheme,
                    darkTheme: appThemeDark,
                    themeMode: themeMode,
                    // Null until the user explicitly picks a language in the
                    // Account tab — `localeResolutionCallback` below then keeps
                    // following the device locale, same as before that choice.
                    locale: locale,
                    supportedLocales: AppLocalizationsSetup.supportedLocales,
                    localizationsDelegates:
                        AppLocalizationsSetup.localizationsDelegates,
                    localeResolutionCallback:
                        AppLocalizationsSetup.localeResolutionCallback,
                    routerConfig: AppRoutes.router,
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
