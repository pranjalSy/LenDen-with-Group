import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Fades its child in while it comes up a little, once, when it first appears.
/// Give neighbours a growing [delay] and they arrive one after another.
/// At once with "Remove animations".
class EnterUp extends StatefulWidget {
  const EnterUp({super.key, required this.child, this.enter = true, this.delay = Duration.zero, this.when});

  final Widget child;

  /// False shows it in place from the start. Read once.
  final bool enter;
  final Duration delay;

  /// Waits, hidden, until this is true. Null: right away.
  final ValueListenable<bool>? when;

  static const Duration duration = Duration(milliseconds: 420);
  static const double rise = 18;

  @override
  State<EnterUp> createState() => _EnterUpState();
}

class _EnterUpState extends State<EnterUp> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<double> _in;
  bool _begun = false;

  @override
  void initState() {
    super.initState();
    final all = widget.delay + EnterUp.duration;
    _ctl = AnimationController(vsync: this, duration: all, value: widget.enter ? 0 : 1);
    _in = CurvedAnimation(
      parent: _ctl,
      curve: Interval(widget.delay.inMicroseconds / all.inMicroseconds, 1, curve: Curves.easeOutCubic),
    );
    if (widget.enter) widget.when?.addListener(_begin);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.enter) _begin();
  }

  void _begin() {
    if (_begun || !(widget.when?.value ?? true)) return;
    _begun = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctl.value = 1;
    } else {
      _ctl.forward();
    }
  }

  @override
  void dispose() {
    widget.when?.removeListener(_begin);
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _in,
    child: AnimatedBuilder(
      animation: _in,
      builder: (context, child) => Transform.translate(offset: Offset(0, EnterUp.rise * (1 - _in.value)), child: child),
      child: widget.child,
    ),
  );
}
