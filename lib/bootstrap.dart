import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/db/database.dart';
import 'core/db/db_connection.dart';
import 'core/db/db_providers.dart';
import 'core/security/secret_store.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'features/lock/logic/lock_logic.dart';

/// Opens the encrypted database, reads the settings, then starts the app.
/// "Reset app" closes everything, deletes it, and runs this again.
class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _Booted {
  const _Booted(this.db, this.settings);
  final AppDatabase db;
  final AppSettings settings;
}

class _BootstrapState extends State<Bootstrap> {
  late Future<_Booted> _boot = _load();
  Key _scopeKey = UniqueKey();

  static Future<_Booted> _load() async {
    final db = await openLenDenDatabase();
    final settings = await SettingsRepository(db).load();
    return _Booted(db, settings);
  }

  /// Deletes the database file and every secret, then starts from onboarding.
  Future<void> _reset(AppDatabase db) async {
    await db.close();
    final dir = await getApplicationSupportDirectory();
    for (final name in <String>['lenden.db', 'lenden.db-wal', 'lenden.db-shm', 'lenden.db-journal']) {
      final f = File(p.join(dir.path, name));
      if (await f.exists()) await f.delete();
    }
    await const SecureSecretStore().deleteAll();
    if (!mounted) return;
    setState(() {
      _boot = _load();
      _scopeKey = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Booted>(
      future: _boot,
      builder: (context, snap) {
        final b = snap.data;
        if (b == null) {
          // Same colour as the splash, so there is no flash.
          final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
          return ColoredBox(color: dark ? LdColors.dark.bg : LdColors.light.bg);
        }
        return ProviderScope(
          key: _scopeKey,
          overrides: [
            databaseProvider.overrideWithValue(b.db),
            initialSettingsProvider.overrideWithValue(b.settings),
            appResetProvider.overrideWithValue(() => _reset(b.db)),
          ],
          child: const LenDenApp(),
        );
      },
    );
  }
}
