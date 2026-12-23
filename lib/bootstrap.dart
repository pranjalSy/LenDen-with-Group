import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'shared/widgets/splash_view.dart';
import 'core/db/database.dart';
import 'core/db/db_connection.dart';
import 'core/db/db_providers.dart';
import 'core/security/secret_store.dart';
import 'core/settings/app_settings.dart';
import 'features/ads/ads.dart';
import 'features/lock/logic/lock_logic.dart';

/// Opens the encrypted database, reads the settings, then starts the app.
/// "Reset app" closes everything, deletes it, and runs this again.
class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});

  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _Booted {
  const _Booted(this.db, this.settings, this.solidGlass);
  final AppDatabase db;
  final AppSettings settings;
  final bool solidGlass;
}

class _BootstrapState extends State<Bootstrap> {
  late Future<_Booted> _boot = _load();
  Key _scopeKey = UniqueKey();

  /// The splash stays at least this long, so it reads as a splash and not
  /// a flicker; opening the database usually takes less.
  static const Duration minSplash = Duration(milliseconds: 800);

  static Future<_Booted> _load() async {
    final shown = Future<void>.delayed(minSplash);
    final db = await openLenDenDatabase();
    final settings = await SettingsRepository(db).load();
    final solidGlass = await _needsSolidGlass();
    await shown;
    return _Booted(db, settings, solidGlass);
  }

  /// Android 9 or lower and low-RAM phones skip the blur (MainActivity.kt).
  static Future<bool> _needsSolidGlass() async {
    try {
      return await const MethodChannel('com.lenden.app/device').invokeMethod<bool>('needsSolidGlass') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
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
        // The same picture as Android's splash while the database opens, then
        // a short fade into the app.
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: b == null ? const SplashView(key: ValueKey<String>('splash')) : _app(b),
        );
      },
    );
  }

  Widget _app(_Booted b) {
    return ProviderScope(
      key: _scopeKey,
      overrides: [
        databaseProvider.overrideWithValue(b.db),
        initialSettingsProvider.overrideWithValue(b.settings),
        solidGlassProvider.overrideWithValue(b.solidGlass),
        adsEnabledProvider.overrideWithValue(true),
        appResetProvider.overrideWithValue(() => _reset(b.db)),
      ],
      child: const LenDenApp(),
    );
  }
}
