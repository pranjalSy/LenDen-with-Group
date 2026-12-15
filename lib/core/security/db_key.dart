import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the database key in the Android Keystore via flutter_secure_storage.
class DbKeyStore {
  // ignore: prefer_initializing_formals
  const DbKeyStore({FlutterSecureStorage storage = const FlutterSecureStorage()}) : _storage = storage;

  final FlutterSecureStorage _storage;

  static const String _name = 'db_key';

  /// The key as 64 hex characters, created on first launch with Random.secure().
  Future<String> readOrCreateHex() async {
    final existing = await _storage.read(key: _name);
    if (existing != null && existing.length == 64) return existing;
    final hex = newHexKey();
    await _storage.write(key: _name, value: hex);
    return hex;
  }

  /// Removes the key (Reset app / Delete all data). The old file can't be read after this.
  Future<void> delete() => _storage.delete(key: _name);

  /// 32 random bytes as hex.
  static String newHexKey([Random? random]) {
    final r = random ?? Random.secure();
    return List<String>.generate(32, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
