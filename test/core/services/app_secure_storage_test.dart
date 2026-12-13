import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/guest/guest_session_local_data_source.dart';
import 'package:ssm/core/services/local_storage/app_secure_storage.dart';

import '../../helpers/fake_flutter_secure_storage.dart';

void main() {
  group('AppSecureStorageImpl — corrupted entries', () {
    test('an undecryptable access token reads as null', () async {
      final AppSecureStorageImpl storage = AppSecureStorageImpl(
        instance: FakeFlutterSecureStorage(corrupted: <String>{'accessToken'}),
      );

      expect(await storage.getAccessToken(), isNull);
    });

    test('an undecryptable access token is discarded', () async {
      final FakeFlutterSecureStorage fake = FakeFlutterSecureStorage(
        corrupted: <String>{'accessToken'},
      );

      await AppSecureStorageImpl(instance: fake).getAccessToken();

      expect(fake.holds('accessToken'), isFalse);
    });

    test('a token saved after recovery reads back', () async {
      final AppSecureStorageImpl storage = AppSecureStorageImpl(
        instance: FakeFlutterSecureStorage(corrupted: <String>{'accessToken'}),
      );
      await storage.getAccessToken();

      await storage.saveAccessToken('fresh');

      expect(await storage.getAccessToken(), 'fresh');
    });

    test('an undecryptable device token reads as null', () async {
      final AppSecureStorageImpl storage = AppSecureStorageImpl(
        instance: FakeFlutterSecureStorage(corrupted: <String>{'deviceToken'}),
      );

      expect(await storage.getDeviceToken(), isNull);
    });
  });

  group('GuestSessionLocalDataSourceImpl — corrupted entries', () {
    test('an undecryptable guest session reads as null', () async {
      final GuestSessionLocalDataSourceImpl local =
          GuestSessionLocalDataSourceImpl(
            storage: FakeFlutterSecureStorage(
              corrupted: <String>{'guestSession'},
            ),
          );

      expect(await local.read(), isNull);
    });

    test('an undecryptable guest session is discarded', () async {
      final FakeFlutterSecureStorage fake = FakeFlutterSecureStorage(
        corrupted: <String>{'guestSession'},
      );

      await GuestSessionLocalDataSourceImpl(storage: fake).read();

      expect(fake.holds('guestSession'), isFalse);
    });
  });
}
