import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Hashes the PIN and the security answer.
abstract interface class SecretHasher {
  Future<List<int>> hash(String secret, List<int> salt);
}

/// Argon2id with the TRD's parameters: 19 MiB, 2 iterations, parallelism 1,
/// 32-byte output. Runs in a background isolate so the PIN pad never freezes.
class Argon2idHasher implements SecretHasher {
  const Argon2idHasher({this.memoryKib = 19 * 1024, this.iterations = 2});

  final int memoryKib;
  final int iterations;

  @override
  Future<List<int>> hash(String secret, List<int> salt) {
    final m = memoryKib, t = iterations;
    final s = List<int>.of(salt);
    return Isolate.run(() async {
      final algo = Argon2id(parallelism: 1, memory: m, iterations: t, hashLength: 32);
      final key = await algo.deriveKey(secretKey: SecretKey(utf8.encode(secret)), nonce: s);
      return key.extractBytes();
    });
  }
}

/// 16 random bytes for a salt.
List<int> newSalt([Random? random]) {
  final r = random ?? Random.secure();
  return List<int>.generate(16, (_) => r.nextInt(256));
}

/// Compares two byte lists in constant time.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// The security answer before hashing: trimmed, inner spaces collapsed to one,
/// lower case. "  St.  Xavier's " and "st. xavier's" match.
String normalizeAnswer(String answer) => answer.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
