import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../security/db_key.dart';
import 'database.dart';

/// Opens the encrypted database file in the app's private folder.
///
/// The SQLCipher key is 32 random bytes kept only in the Android Keystore
/// (flutter_secure_storage); see [DbKeyStore].
Future<AppDatabase> openLenDenDatabase({DbKeyStore keys = const DbKeyStore()}) async {
  final hexKey = await keys.readOrCreateHex();
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'lenden.db'));
  return AppDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (db) {
        // A raw 32-byte key: no key derivation needed.
        db.execute("PRAGMA key = \"x'$hexKey'\"");
        // Fails fast if this SQLite build has no SQLCipher.
        final cipher = db.select('PRAGMA cipher_version');
        if (cipher.isEmpty) {
          throw StateError('SQLCipher is not available; refusing to open an unencrypted database.');
        }
      },
    ),
  );
}

/// Used by tests and by "Delete all data": an executor for a given file.
QueryExecutor encryptedExecutor(File file, String hexKey) => NativeDatabase(
      file,
      setup: (db) => db.execute("PRAGMA key = \"x'$hexKey'\""),
    );
