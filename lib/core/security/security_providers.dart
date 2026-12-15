import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/app_settings.dart';
import 'auth_service.dart';
import 'biometrics.dart';
import 'secret_hasher.dart';
import 'secret_store.dart';

final secretStoreProvider = Provider<SecretStore>((ref) => const SecureSecretStore());
final secretHasherProvider = Provider<SecretHasher>((ref) => const Argon2idHasher());
final biometricsProvider = Provider<Biometrics>((ref) => LocalBiometrics());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(
    store: ref.watch(secretStoreProvider),
    hasher: ref.watch(secretHasherProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Whether the phone can do fingerprint unlock (checked once).
final biometricAvailableProvider = FutureProvider<bool>((ref) => ref.watch(biometricsProvider).isAvailable());

/// Locked or not. Cold start is always locked (after onboarding); coming back
/// after 60 seconds or more in the background locks again.
class LockController extends Notifier<bool> {
  static const Duration backgroundLimit = Duration(seconds: 60);

  DateTime? _pausedAt;

  @override
  bool build() => ref.read(initialSettingsProvider).onboardingDone;

  void unlock() => state = false;
  void lock() => state = true;

  void onLifecycle(AppLifecycleState s) {
    final now = ref.read(clockProvider)();
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _pausedAt ??= now;
    } else if (s == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      final done = ref.read(appSettingsProvider).onboardingDone;
      if (done && at != null && now.difference(at) >= backgroundLimit) state = true;
    }
  }
}

final lockProvider = NotifierProvider<LockController, bool>(LockController.new);
