import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/security/auth_service.dart';
import 'package:lenden/core/security/secret_hasher.dart';
import 'package:lenden/core/security/secret_store.dart';

/// Fast stand-in for Argon2id in tests.
class FakeHasher implements SecretHasher {
  @override
  Future<List<int>> hash(String secret, List<int> salt) async => <int>[...utf8.encode(secret), ...salt];
}

void main() {
  late MemorySecretStore store;
  late DateTime now;
  late AuthService auth;

  setUp(() {
    store = MemorySecretStore();
    now = DateTime(2026, 12, 15, 10);
    auth = AuthService(store: store, hasher: FakeHasher(), clock: () => now);
  });

  test('stores only a salted hash, never the PIN', () async {
    await auth.setPin('4821');
    expect(await auth.hasPin(), isTrue);
    expect(store.values.keys, containsAll(<String>['pin_hash', 'pin_salt']));
    expect(store.values.values.any((v) => v == '4821'), isFalse);
    expect(base64Decode(store.values['pin_salt']!).length, 16);
  });

  test('right PIN is ok, wrong PIN counts down', () async {
    await auth.setPin('4821');
    expect(await auth.checkPin('4821'), isA<CheckOk>());
    final r = await auth.checkPin('1111');
    expect(r, isA<CheckWrong>().having((w) => w.triesLeft, 'triesLeft', 4));
  });

  test('5 wrong PINs wait 30 seconds, then it works again', () async {
    await auth.setPin('4821');
    for (var i = 0; i < 4; i++) {
      expect(await auth.checkPin('0000'), isA<CheckWrong>());
    }
    final locked = await auth.checkPin('0000');
    expect(locked, isA<CheckLocked>().having((l) => l.until, 'until', now.add(const Duration(seconds: 30))));

    // Even the right PIN is refused during the wait.
    expect(await auth.checkPin('4821'), isA<CheckLocked>());
    expect(await auth.pinLockedUntil(), isNotNull);

    now = now.add(const Duration(seconds: 31));
    expect(await auth.pinLockedUntil(), isNull);
    expect(await auth.checkPin('4821'), isA<CheckOk>());
  });

  test('the wait survives a restart (new service, same store)', () async {
    await auth.setPin('4821');
    for (var i = 0; i < 5; i++) {
      await auth.checkPin('0000');
    }
    final restarted = AuthService(store: store, hasher: FakeHasher(), clock: () => now);
    expect(await restarted.checkPin('4821'), isA<CheckLocked>());
  });

  test('right PIN resets the wrong count', () async {
    await auth.setPin('4821');
    for (var i = 0; i < 4; i++) {
      await auth.checkPin('0000');
    }
    await auth.checkPin('4821');
    expect(await auth.checkPin('0000'), isA<CheckWrong>().having((w) => w.triesLeft, 'triesLeft', 4));
  });

  test('answer ignores case and extra spaces', () async {
    await auth.setAnswer("St. Xavier's");
    expect(await auth.checkAnswer("  st.   XAVIER'S "), isA<CheckOk>());
    expect(await auth.checkAnswer('St Xaviers'), isA<CheckWrong>());
  });

  test('5 wrong answers wait 5 minutes', () async {
    await auth.setAnswer('blue');
    for (var i = 0; i < 4; i++) {
      await auth.checkAnswer('red');
    }
    final r = await auth.checkAnswer('red');
    expect(r, isA<CheckLocked>().having((l) => l.until, 'until', now.add(const Duration(minutes: 5))));
  });

  test('normalizeAnswer', () {
    expect(normalizeAnswer('  Hello   World '), 'hello world');
  });

  test('constantTimeEquals', () {
    expect(constantTimeEquals(<int>[1, 2, 3], <int>[1, 2, 3]), isTrue);
    expect(constantTimeEquals(<int>[1, 2, 3], <int>[1, 2, 4]), isFalse);
    expect(constantTimeEquals(<int>[1, 2], <int>[1, 2, 3]), isFalse);
  });

  test('real Argon2id: same input same hash, different salt different hash', () async {
    const h = Argon2idHasher(memoryKib: 256, iterations: 1);
    final salt = List<int>.filled(16, 7);
    final a = await h.hash('4821', salt);
    final b = await h.hash('4821', salt);
    final c = await h.hash('4821', List<int>.filled(16, 8));
    expect(a.length, 32);
    expect(constantTimeEquals(a, b), isTrue);
    expect(constantTimeEquals(a, c), isFalse);
  });
}
