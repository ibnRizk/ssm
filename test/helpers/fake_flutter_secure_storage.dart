import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The exact error an Android device threw once its Keystore key no longer
/// matched the stored ciphertext.
PlatformException badDecryptException() => PlatformException(
  code: 'Exception encountered',
  message: 'read',
  details:
      'javax.crypto.BadPaddingException: error:1e000065:Cipher '
      'functions:OPENSSL_internal:BAD_DECRYPT',
);

/// In-memory [FlutterSecureStorage]. Keys in [corrupted] throw [readError]
/// on read until deleted, like an undecryptable Keystore entry.
class FakeFlutterSecureStorage implements FlutterSecureStorage {
  final Map<String, String> values;
  final Set<String> corrupted;
  PlatformException Function() readError;
  bool failDeletes = false;
  int deleteAllCalls = 0;

  FakeFlutterSecureStorage({
    Map<String, String>? values,
    Set<String>? corrupted,
    PlatformException Function()? readError,
  }) : values = values ?? <String, String>{},
       corrupted = corrupted ?? <String>{},
       readError = readError ?? badDecryptException;

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (corrupted.contains(key)) throw readError();
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    corrupted.remove(key);
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failDeletes) throw badDecryptException();
    corrupted.remove(key);
    values.remove(key);
  }

  @override
  Future<void> deleteAll({
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    deleteAllCalls++;
    corrupted.clear();
    values.clear();
  }

  bool holds(String key) => values.containsKey(key) || corrupted.contains(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
