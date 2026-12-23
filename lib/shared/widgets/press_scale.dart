import 'package:flutter/widgets.dart';

/// Shrinks a tile a little while a finger is on it. [builder] gets a callback
/// to report the press: a tap's down and up, or an InkWell's highlight.
///
/// Long lists use it on every tile, so it costs one transform until a tile is
/// first pressed. Off with "Remove animations".
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.builder});

  final Widget Function(ValueChanged<bool> onPress) builder;

  static const double pressed = 0.965;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _scale = ValueNotifier<double>(1);

  /// Made on the first press.
  AnimationController? _ctl;

  void _press(bool down) {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    if (!down && _ctl == null) return;
    final ctl = _ctl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 180),
    )..addListener(() => _scale.value = 1 - (1 - PressScale.pressed) * Curves.easeOut.transform(_ctl!.value));
    if (down) {
      ctl.forward();
    } else if (ctl.isAnimating) {
      // A quick tap: finish the press first, so it can be seen.
      ctl.forward().whenCompleteOrCancel(() {
        if (mounted) ctl.reverse();
      });
    } else {
      ctl.reverse();
    }
  }

  @override
  void dispose() {
    _ctl?.dispose();
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: _scale,
    builder: (context, v, child) => Transform.scale(scale: v, child: child),
    child: widget.builder(_press),
  );
}
