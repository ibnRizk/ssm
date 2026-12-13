import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ssm/core/api/app_interceptors.dart';
import 'package:ssm/core/api/dio_consumer.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/services/local_storage/app_secure_storage.dart';
import 'package:ssm/core/services/local_storage/app_shared_preferences.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_flutter_secure_storage.dart';

const String _rawError = 'javax.crypto.SomethingInternal: secret detail';

void main() {
  setUp(() async {
    dotenv.testLoad();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    ServiceLocator.instance
      ..registerSingleton<AppSharedPreferences>(
        AppSharedPreferencesImpl(instance: prefs),
      )
      ..registerSingleton<AppInterceptors>(AppInterceptors())
      ..registerSingleton<LogInterceptor>(LogInterceptor())
      // A non-platform failure while reading the token, before the request
      // is sent: it lands in `_request`'s catch-all.
      ..registerSingleton<AppSecureStorage>(
        AppSecureStorageImpl(
          instance: FakeFlutterSecureStorage(
            corrupted: <String>{'accessToken'},
            readError: () => throw StateError(_rawError),
          ),
        ),
      );
  });

  tearDown(() => ServiceLocator.instance.reset());

  test('an unexpected error maps to a ServerException without its raw '
      'message', () async {
    final DioConsumerImpl consumer = DioConsumerImpl(client: Dio());

    await expectLater(
      consumer.get('/anything'),
      throwsA(const ServerException()),
    );
  });
}
