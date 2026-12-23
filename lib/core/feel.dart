import 'dart:async';

import 'package:flutter/services.dart';

/// How the app's moments feel in the hand: one place, so the same thing always
/// feels the same. Android drops these when the phone's touch feedback is off.
/// No sounds, at the owner's request.
abstract final class Feel {
  /// A key on the PIN pad.
  static void key() => unawaited(HapticFeedback.selectionClick());

  /// The right PIN or fingerprint.
  static void unlocked() => unawaited(HapticFeedback.lightImpact());

  /// A wrong PIN.
  static void wrong() => unawaited(HapticFeedback.heavyImpact());

  /// Money saved: an entry, a bill, a settlement.
  static void saved() => unawaited(HapticFeedback.mediumImpact());

  static void deleted() => unawaited(HapticFeedback.mediumImpact());

  /// Undo.
  static void restored() => unawaited(HapticFeedback.lightImpact());

  /// The + menu opens.
  static void opened() => unawaited(HapticFeedback.lightImpact());

  /// Small steps: a tab, another month, a total coming to rest.
  static void tick() => unawaited(HapticFeedback.selectionClick());
}
