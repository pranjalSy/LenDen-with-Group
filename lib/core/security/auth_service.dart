import 'dart:convert';

import 'secret_hasher.dart';
import 'secret_store.dart';

/// The result of checking a PIN or a security answer.
sealed class CheckResult {
  const CheckResult();
}

class CheckOk extends CheckResult {
  const CheckOk();
}

/// Wrong; [triesLeft] before the wait starts.
class CheckWrong extends CheckResult {
  const CheckWrong(this.triesLeft);
  final int triesLeft;
}

/// Too many wrong tries; try again after [until].
class CheckLocked extends CheckResult {
  const CheckLocked(this.until);
  final DateTime until;
}

/// One secret (PIN or answer) with its own attempt limit.
class _Secret {
  const _Secret(this.name, this.maxTries, this.wait);
  final String name;
  final int maxTries;
  final Duration wait;

  String get hashKey => '${name}_hash';
  String get saltKey => '${name}_salt';
  String get failKey => '${name}_fail_count';
  String get untilKey => '${name}_locked_until';
}

/// PIN and security answer: hashing, checking and wrong-try limits.
///
/// Hashes, salts and counters live in secure storage (TRD "Secure storage
/// keys"); counters survive a restart. Right answer resets the count.
class AuthService {
  AuthService({required this.store, required this.hasher, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final SecretStore store;
  final SecretHasher hasher;
  final DateTime Function() _now;

  static const _pin = _Secret('pin', 5, Duration(seconds: 30));
  static const _answer = _Secret('answer', 5, Duration(minutes: 5));

  static const int maxTries = 5;

  Future<bool> hasPin() async => await store.read(_pin.hashKey) != null;

  Future<void> setPin(String pin) => _set(_pin, pin);
  Future<void> setAnswer(String answer) => _set(_answer, normalizeAnswer(answer));

  Future<CheckResult> checkPin(String pin) => _check(_pin, pin);
  Future<CheckResult> checkAnswer(String answer) => _check(_answer, normalizeAnswer(answer));

  /// When the PIN pad is waiting, or null.
  Future<DateTime?> pinLockedUntil() => _lockedUntil(_pin);
  Future<DateTime?> answerLockedUntil() => _lockedUntil(_answer);

  Future<void> _set(_Secret s, String value) async {
    final salt = newSalt();
    final hash = await hasher.hash(value, salt);
    await store.write(s.saltKey, base64Encode(salt));
    await store.write(s.hashKey, base64Encode(hash));
    await _clearFails(s);
  }

  Future<CheckResult> _check(_Secret s, String value) async {
    final until = await _lockedUntil(s);
    if (until != null) return CheckLocked(until);

    final hashB64 = await store.read(s.hashKey);
    final saltB64 = await store.read(s.saltKey);
    if (hashB64 == null || saltB64 == null) return const CheckWrong(0);

    final hash = await hasher.hash(value, base64Decode(saltB64));
    if (constantTimeEquals(hash, base64Decode(hashB64))) {
      await _clearFails(s);
      return const CheckOk();
    }

    final fails = int.parse(await store.read(s.failKey) ?? '0') + 1;
    if (fails >= s.maxTries) {
      final lockUntil = _now().add(s.wait);
      await store.write(s.untilKey, '${lockUntil.millisecondsSinceEpoch}');
      await store.write(s.failKey, '0');
      return CheckLocked(lockUntil);
    }
    await store.write(s.failKey, '$fails');
    return CheckWrong(s.maxTries - fails);
  }

  Future<DateTime?> _lockedUntil(_Secret s) async {
    final raw = await store.read(s.untilKey);
    if (raw == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(int.parse(raw));
    if (_now().isBefore(until)) return until;
    await store.delete(s.untilKey);
    return null;
  }

  Future<void> _clearFails(_Secret s) async {
    await store.delete(s.failKey);
    await store.delete(s.untilKey);
  }
}
