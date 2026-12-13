import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/services/local_storage/secure_storage_recovery.dart';

import '../../helpers/fake_flutter_secure_storage.dart';

PlatformException _keychainLocked() => PlatformException(
  code: '-25308',
  message: 'User interaction is not allowed.',
);

void main() {
  group('isSecureStorageDecryptionFailure', () {
    test('recognises the Android BAD_DECRYPT error', () {
      expect(isSecureStorageDecryptionFailure(badDecryptException()), isTrue);
    });

    test('recognises an AEADBadTagException', () {
      expect(
        isSecureStorageDecryptionFailure(
          PlatformException(
            code: 'Exception encountered',
            details: 'javax.crypto.AEADBadTagException',
          ),
        ),
        isTrue,
      );
    });

    test('does not treat a locked keychain as corruption', () {
      expect(isSecureStorageDecryptionFailure(_keychainLocked()), isFalse);
    });
  });

  group('readOrRecover', () {
    test('returns the stored value when readable', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        values: <String, String>{'k': 'v'},
      );

      expect(await storage.readOrRecover(key: 'k'), 'v');
    });

    test('an undecryptable value reads as null', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        corrupted: <String>{'k'},
      );

      expect(await storage.readOrRecover(key: 'k'), isNull);
    });

    test('an undecryptable value is deleted', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        corrupted: <String>{'k'},
      );

      await storage.readOrRecover(key: 'k');

      expect(storage.holds('k'), isFalse);
    });

    test('only the undecryptable key is deleted', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        values: <String, String>{'other': 'kept'},
        corrupted: <String>{'k'},
      );

      await storage.readOrRecover(key: 'k');

      expect(storage.values['other'], 'kept');
    });

    test('wipes the store when the corrupt key cannot be deleted', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        corrupted: <String>{'k'},
      )..failDeletes = true;

      expect(await storage.readOrRecover(key: 'k'), isNull);
      expect(storage.deleteAllCalls, 1);
    });

    test('a transient platform error reads as null', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        corrupted: <String>{'k'},
        readError: _keychainLocked,
      );

      expect(await storage.readOrRecover(key: 'k'), isNull);
    });

    test('a transient platform error keeps the stored value', () async {
      final FakeFlutterSecureStorage storage = FakeFlutterSecureStorage(
        corrupted: <String>{'k'},
        readError: _keychainLocked,
      );

      await storage.readOrRecover(key: 'k');

      expect(storage.holds('k'), isTrue);
    });
  });
}
