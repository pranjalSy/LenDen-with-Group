import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';

/// Four dots and the app's own keypad. Calls [onCompleted] after 4 digits.
///
/// Use a `GlobalKey<PinPadState>` to [PinPadState.clear] it, with a shake
/// for a wrong PIN.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onCompleted,
    this.length = 4,
    this.leadingIcon,
    this.leadingLabel,
    this.onLeading,
    this.enabled = true,
    this.busy = false,
    this.done = false,
    this.onDone,
  });

  final ValueChanged<String> onCompleted;
  final int length;

  /// Optional key at bottom-left, e.g. fingerprint.
  final IconData? leadingIcon;
  final String? leadingLabel;
  final VoidCallback? onLeading;
  final bool enabled;

  /// The PIN is being checked: the four dots slide together into a spinner.
  final bool busy;

  /// The PIN was right: the spinner turns into a tick that pops in, then
  /// [onDone] runs (open the app). A wrong PIN just ends [busy]: the dots
  /// spread back out and [PinPadState.clear] shakes them.
  final bool done;
  final VoidCallback? onDone;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> with TickerProviderStateMixin {
  String _digits = '';
  late final AnimationController _shake;

  /// 0 = four dots, 1 = merged into one spinner in the middle.
  late final AnimationController _merge;

  /// The success tick: pops in over the first 60%, then holds so it is seen.
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
    _merge = AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
    _tick = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) widget.onDone?.call();
      });
  }

  @override
  void didUpdateWidget(PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    final still = MediaQuery.disableAnimationsOf(context);
    if (widget.done && !old.done) {
      HapticFeedback.lightImpact();
      _merge.value = 1;
      if (still) {
        // Reaching 1 calls onDone (the status listener), so only once; after
        // this frame, because onDone changes the route.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _tick.value = 1;
        });
      } else {
        _tick.forward(from: 0);
      }
    } else if (widget.busy && !old.busy) {
      if (still) {
        _merge.value = 1;
      } else {
        _merge.forward();
      }
    } else if (!widget.busy && old.busy && !widget.done) {
      if (still) {
        _merge.value = 0;
      } else {
        _merge.reverse();
      }
    }
  }

  /// Empties the dots; [shake] for a wrong PIN.
  void clear({bool shake = false}) {
    setState(() => _digits = '');
    if (shake) {
      HapticFeedback.heavyImpact();
      if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    _merge.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _add(String d) {
    if (!widget.enabled || _digits.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _digits += d);
    if (_digits.length == widget.length) {
      final pin = _digits;
      // Let the last dot fill before moving on.
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (mounted) widget.onCompleted(pin);
      });
    }
  }

  void _back() {
    if (!widget.enabled || _digits.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  /// The dots, or, while checking, the dots sliding together into a spinner
  /// in the middle; when right, a tick in a brand circle.
  Widget _dots(LdColors c) {
    const dot = 12.0, gap = Ld.space2 * 2, badge = 36.0;
    final n = widget.length;
    final width = n * dot + (n - 1) * gap;
    final m = Curves.easeInOutCubic.transform(_merge.value);
    final t = _tick.value;
    return SizedBox(
      width: width,
      height: badge,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: <Widget>[
          for (var i = 0; i < n; i++)
            Transform.translate(
              // From its own place to the middle as the PIN is checked.
              offset: Offset((i * (dot + gap) + dot / 2 - width / 2) * (1 - m), 0),
              child: Opacity(
                opacity: (1 - m * 1.4).clamp(0.0, 1.0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _digits.length ? c.text : Colors.transparent,
                    border: i < _digits.length ? null : Border.all(color: c.borderControl, width: 1.5),
                  ),
                ),
              ),
            ),
          if (m > 0 && t == 0)
            Opacity(
              opacity: m,
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: c.brand),
              ),
            ),
          if (widget.done)
            Transform.scale(
              scale: Curves.easeOutBack.transform((t / 0.6).clamp(0.0, 1.0)),
              child: Container(
                width: badge,
                height: badge,
                decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle),
                child: Icon(Icons.check_rounded, size: 22, color: c.onBrand),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget key(String d) => _Key(label: d, onTap: widget.enabled ? () => _add(d) : null, child: Text(d, style: LdType.title.copyWith(fontSize: 28, fontWeight: FontWeight.w400, color: c.text)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_shake, _merge, _tick]),
          builder: (context, _) => Transform.translate(
            offset: Offset(math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value), 0),
            child: Semantics(
              label: widget.done
                  ? 'PIN accepted'
                  : (widget.busy ? 'Checking PIN' : '${_digits.length} of ${widget.length} digits entered'),
              liveRegion: true,
              excludeSemantics: true,
              child: _dots(c),
            ),
          ),
        ),
        const SizedBox(height: Ld.space8),
        for (final row in const <List<String>>[
          <String>['1', '2', '3'],
          <String>['4', '5', '6'],
          <String>['7', '8', '9'],
        ]) ...<Widget>[
          Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            key(row[0]),
            const SizedBox(width: Ld.space6),
            key(row[1]),
            const SizedBox(width: Ld.space6),
            key(row[2]),
          ]),
          const SizedBox(height: Ld.space3),
        ],
        Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
          if (widget.leadingIcon != null)
            _Key(
              label: widget.leadingLabel ?? '',
              ghost: true,
              onTap: widget.onLeading,
              child: Icon(widget.leadingIcon, size: 28, color: c.textSecondary),
            )
          else
            const SizedBox(width: 72, height: 72),
          const SizedBox(width: Ld.space6),
          key('0'),
          const SizedBox(width: Ld.space6),
          _Key(
            label: 'Delete',
            ghost: true,
            onTap: widget.enabled ? _back : null,
            child: Icon(Icons.backspace_outlined, size: 26, color: c.textSecondary),
          ),
        ]),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.child, this.onTap, this.ghost = false});

  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      // excludeSemantics drops the InkWell's tap, so give TalkBack its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: ghost ? Colors.transparent : c.surface3,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: SizedBox(width: 72, height: 72, child: Center(child: child))),
      ),
    );
  }
}
