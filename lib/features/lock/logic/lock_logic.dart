import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Set to true only after the fingerprint or the right security answer in
/// Forgot PIN, so "Set a new PIN" can't be opened any other way.
class PinResetGate extends Notifier<bool> {
  @override
  bool build() => false;

  void allow() => state = true;
  void close() => state = false;
}

final pinResetGateProvider = NotifierProvider<PinResetGate, bool>(PinResetGate.new);

/// Deletes everything and starts onboarding again. Bootstrap overrides this
/// with the real thing (close DB, delete file, clear secure storage, restart).
final appResetProvider = Provider<Future<void> Function()>(
  (ref) => () async => throw UnimplementedError('appResetProvider must be overridden'),
);

/// "0:27" for a wait.
String formatWait(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
