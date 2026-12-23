import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/security_providers.dart';
import '../../core/settings/app_settings.dart';
import 'network.dart';

final networkSourceProvider = Provider<NetworkSource>((ref) => const AlwaysOnline());

/// Is there working internet? True until the phone says otherwise.
class OnlineNotifier extends Notifier<bool> {
  @override
  bool build() {
    final sub = ref.watch(networkSourceProvider).online.listen((on) => state = on, onError: (Object _) {});
    ref.onDispose(sub.cancel);
    return true;
  }

  Future<bool> check() async {
    final on = await ref.read(networkSourceProvider).check();
    if (ref.mounted) state = on;
    return on;
  }
}

final onlineProvider = NotifierProvider<OnlineNotifier, bool>(OnlineNotifier.new);

/// Is the app closed off until the internet is back (OfflineGate)? Only once
/// it is unlocked, so the PIN always comes first.
class OfflineBlock extends Notifier<bool> {
  /// Changing from Wi-Fi to mobile data takes a moment without either.
  static const Duration grace = Duration(milliseconds: 1200);

  @override
  bool build() {
    final onboarded = ref.watch(appSettingsProvider.select((s) => s.onboardingDone));
    if (ref.watch(onlineProvider) || ref.watch(lockProvider) || !onboarded) return false;
    final timer = Timer(grace, () => state = true);
    ref.onDispose(timer.cancel);
    return false;
  }
}

final offlineBlockProvider = NotifierProvider<OfflineBlock, bool>(OfflineBlock.new);
