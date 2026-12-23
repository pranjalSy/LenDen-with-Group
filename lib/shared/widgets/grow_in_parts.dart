import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Builds a tab a piece per frame instead of all at once, which froze the app
/// for a moment on the first visit. The tab's branch is preloaded, so it grows
/// behind Home while nothing moves there and is usually done before it is
/// opened; opened sooner, it carries on in view.
///
/// In build: show nothing until [started], then the first [parts] pieces, and
/// call [grow] while any are missing.
mixin GrowInParts<T extends StatefulWidget> on State<T> {
  int parts = 0;

  /// Pieces after which the whole screen is shown.
  int get allParts;

  /// How long after Home to begin, so tabs take turns.
  Duration get growDelay;

  bool started = false;

  /// Is this tab on screen now?
  bool shown = false;

  bool _growing = false;
  Timer? _timer;

  /// Runs once, just before the first piece.
  void onGrowStart() {}

  void _begin() {
    started = true;
    onGrowStart();
  }

  void grow() {
    if (_growing || parts >= allParts) return;
    _growing = true;
    if (shown) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _addPart());
    } else {
      _timer = Timer(const Duration(milliseconds: 30), _addPart);
    }
  }

  void _addPart() {
    if (!mounted) return;
    // Behind Home: wait while anything there scrolls or animates.
    if (!shown && SchedulerBinding.instance.transientCallbackCount > 0) {
      _timer = Timer(const Duration(milliseconds: 100), _addPart);
      return;
    }
    _growing = false;
    setState(() => parts++);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off for a tab that is not on screen.
    shown = TickerMode.valuesOf(context).enabled;
    if (started) {
      // Opened while still growing: go on at once, a piece per frame.
      if (shown && _growing) {
        _timer?.cancel();
        _growing = false;
        grow();
      }
    } else if (shown) {
      _timer?.cancel();
      _begin();
    } else {
      _timer ??= Timer(growDelay, () => setState(_begin));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
