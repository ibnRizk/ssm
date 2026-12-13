import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../utils/log_utils.dart';

/// Markers of a value the platform can no longer decrypt — typically an
/// Android Keystore key lost after a backup restore, OS update or app data
/// migration (`BadPaddingException: ... BAD_DECRYPT`). Such a value will
/// never decrypt again, so it is safe to discard.
///
/// `decrypt` alone already covers `bad_decrypt`; the specific names are
/// listed so the known cases stay explicit if the catch-all is ever dropped.
const List<String> _decryptionFailureMarkers = <String>[
  'badpaddingexception',
  'bad_decrypt',
  'aeadbadtagexception',
  'illegalblocksizeexception',
  'decrypt',
];

/// Whether [error] means the stored value is permanently undecryptable, as
/// opposed to a transient failure (e.g. an iOS keychain read before first
/// unlock) where the value is still good and must be kept.
bool isSecureStorageDecryptionFailure(PlatformException error) {
  final String text = '${error.code} ${error.message} ${error.details}'
      .toLowerCase();
  return _decryptionFailureMarkers.any(text.contains);
}

extension SecureStorageRecovery on FlutterSecureStorage {
  /// [read] that never throws a [PlatformException]: an unreadable value
  /// reads as `null` (signed out / nothing stored). A value that can't be
  /// decrypted is also deleted, so the next launch doesn't hit it again.
  Future<String?> readOrRecover({required String key}) async {
    try {
      return await read(key: key);
    } on PlatformException catch (error) {
      if (isSecureStorageDecryptionFailure(error)) {
        Log.w('Secure storage: discarding undecryptable entry "$key"');
        await _discard(key);
      }
      return null;
    }
  }

  /// Deletes [key]; if even that fails the store itself is unusable, so it
  /// is wiped — the alternative is failing on every launch.
  Future<void> _discard(String key) async {
    try {
      await delete(key: key);
    } catch (_) {
      try {
        await deleteAll();
      } catch (_) {
        // Nothing more to do: reads keep falling back to null.
        Log.e('Secure storage: could not clear the store after "$key"');
      }
    }
  }
}
