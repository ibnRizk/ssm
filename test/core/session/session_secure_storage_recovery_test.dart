import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ssm/core/services/local_storage/app_secure_storage.dart';
import 'package:ssm/core/services/local_storage/app_shared_preferences.dart';
import 'package:ssm/core/session/session_cubit.dart';
import 'package:ssm/core/session/session_repository_impl.dart';
import 'package:ssm/core/session/session_state.dart';

import '../../helpers/fake_flutter_secure_storage.dart';

/// The real repository and storage over a Keystore that can no longer
/// decrypt the token — the device that crashed on Home and Login.
void main() {
  late FakeFlutterSecureStorage keystore;
  late SessionCubit cubit;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    keystore = FakeFlutterSecureStorage(corrupted: <String>{'accessToken'});
    cubit = SessionCubit(
      repository: SessionRepositoryImpl(
        secureStorage: AppSecureStorageImpl(instance: keystore),
        sharedPreferences: AppSharedPreferencesImpl(
          instance: await SharedPreferences.getInstance(),
        ),
      ),
    );
  });

  tearDown(() => cubit.close());

  test('an undecryptable token falls back to the guest state', () async {
    await cubit.refresh();

    expect(cubit.state, const SessionGuest(hasSeenOnboarding: false));
  });

  test('refresh discards the corrupt token so it is not hit again', () async {
    await cubit.refresh();

    expect(keystore.holds('accessToken'), isFalse);
  });
}
