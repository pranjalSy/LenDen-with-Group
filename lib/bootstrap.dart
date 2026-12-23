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
import 'core/reveal.dart';
import 'core/security/secret_store.dart';
import 'core/settings/app_settings.dart';
import 'features/ads/ads.dart';
import 'features/lock/logic/lock_logic.dart';
import 'features/online/network.dart';
import 'features/online/online_providers.dart';
import 'features/settings/ui/privacy_screen.dart';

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

class _BootstrapState extends State<Bootstrap> with SingleTickerProviderStateMixin {
  /// Null while the database opens.
  _Booted? _booted;

  /// The splash on its way out, over the first screen; gone at the end.
  late final AnimationController _leave;
  bool _splash = true;
  final ValueNotifier<bool> _revealed = ValueNotifier<bool>(false);
  Key _scopeKey = UniqueKey();

  /// The splash stays at least this long, so it reads as a splash and not
  /// a flicker; opening the database usually takes less.
  static const Duration minSplash = Duration(milliseconds: 800);

  @override
  void initState() {
    super.initState();
    registerFontLicence();
    _leave = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
    _start();
  }

  @override
  void dispose() {
    _leave.dispose();
    _revealed.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final b = await _load();
    if (!mounted) return;
    setState(() => _booted = b);
    // The first screen is built behind the still splash; that is the heavy
    // part, so only then does anything move.
    for (var i = 0; i < 3; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    _revealed.value = true;
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) await _leave.forward();
    if (mounted) setState(() => _splash = false);
  }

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
    _leave.value = 0;
    _revealed.value = false;
    setState(() {
      _booted = null;
      _splash = true;
      _scopeKey = UniqueKey();
    });
    await _start();
  }

  @override
  Widget build(BuildContext context) {
    final b = _booted;
    // The same picture as Android's splash while the database opens, then it
    // makes way for the app.
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: <Widget>[
        if (b != null) _app(b),
        if (_splash)
          IgnorePointer(
            key: const ValueKey<String>('splash'),
            child: SplashView(leave: _leave, toLock: b?.settings.onboardingDone ?? false),
          ),
      ],
    );
  }

  Widget _app(_Booted b) {
    return ProviderScope(
      key: _scopeKey,
      overrides: [
        databaseProvider.overrideWithValue(b.db),
        initialSettingsProvider.overrideWithValue(b.settings),
        solidGlassProvider.overrideWithValue(b.solidGlass),
        revealedProvider.overrideWithValue(_revealed),
        adsEnabledProvider.overrideWithValue(true),
        networkSourceProvider.overrideWithValue(const DeviceNetwork()),
        appResetProvider.overrideWithValue(() => _reset(b.db)),
      ],
      child: const LenDenApp(),
    );
  }
}
