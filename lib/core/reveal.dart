import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True once the splash begins to leave. The first screen is built behind it
/// and waits for this before it moves in. bootstrap.dart overrides it.
final revealedProvider = Provider<ValueListenable<bool>>((ref) => const _Always());

class _Always implements ValueListenable<bool> {
  const _Always();

  @override
  bool get value => true;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
