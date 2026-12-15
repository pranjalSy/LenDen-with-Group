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
  });

  final ValueChanged<String> onCompleted;
  final int length;

  /// Optional key at bottom-left, e.g. fingerprint.
  final IconData? leadingIcon;
  final String? leadingLabel;
  final VoidCallback? onLeading;
  final bool enabled;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _digits = '';
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 360));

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

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget key(String d) => _Key(label: d, onTap: widget.enabled ? () => _add(d) : null, child: Text(d, style: LdType.title.copyWith(fontSize: 28, fontWeight: FontWeight.w400, color: c.text)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(
            offset: Offset(math.sin(_shake.value * math.pi * 6) * 10 * (1 - _shake.value), 0),
            child: child,
          ),
          child: Semantics(
            label: '${_digits.length} of ${widget.length} digits entered',
            liveRegion: true,
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var i = 0; i < widget.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    margin: const EdgeInsets.symmetric(horizontal: Ld.space2),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _digits.length ? c.text : Colors.transparent,
                      border: i < _digits.length ? null : Border.all(color: c.borderControl, width: 1.5),
                    ),
                  ),
              ],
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
