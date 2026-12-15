// Measures the PIN hash time with the TRD's Argon2id settings (target < 1 s).
// Run: dart compile exe tool/bench_argon2.dart -o build/bench.exe, then run it.
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:cryptography/cryptography.dart';

Future<void> main() async {
  final algo = Argon2id(parallelism: 1, memory: 19 * 1024, iterations: 2, hashLength: 32);
  for (var i = 0; i < 3; i++) {
    final sw = Stopwatch()..start();
    final k = await algo.deriveKey(secretKey: SecretKey(utf8.encode('4821')), nonce: List<int>.filled(16, i));
    await k.extractBytes();
    print('run $i: ${sw.elapsedMilliseconds} ms');
  }
}
