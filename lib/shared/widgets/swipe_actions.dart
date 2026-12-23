import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/feel.dart';
import '../../core/theme/app_theme.dart';

/// Only one tile is open at a time: opening one closes the others.
final ValueNotifier<Object?> _openTile = ValueNotifier<Object?>(null);

/// Swipe a tile right to left (screens 2b–2d, 4b–4d):
/// let go part way and it stays open on Edit and Delete; pull past half the
/// width and Delete fills the row with one tick, and letting go deletes.
/// Screen readers get Edit and Delete as custom actions.
class SwipeActions extends StatefulWidget {
  const SwipeActions({super.key, required this.child, required this.onEdit, required this.onDelete});

  final Widget child;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions> with SingleTickerProviderStateMixin {
  static const double _button = 68;
  static const double _gap = 6;
  static const double _open = _button * 2 + _gap * 2;

  late final AnimationController _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<double>? _anim;
  double _dx = 0; // 0 closed, negative = pulled left.
  double _width = 1;
  bool _full = false;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(() => setState(() => _dx = _anim!.value));
    _openTile.addListener(_otherOpened);
  }

  @override
  void dispose() {
    _openTile.removeListener(_otherOpened);
    if (_openTile.value == this) _openTile.value = null;
    _ctl.dispose();
    super.dispose();
  }

  void _otherOpened() {
    if (_openTile.value != this && _dx != 0) _animateTo(0);
  }

  void _animateTo(double target) {
    _anim = Tween<double>(begin: _dx, end: target).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOutCubic));
    _ctl.forward(from: 0);
  }

  void _drag(DragUpdateDetails d) {
    _ctl.stop();
    final next = (_dx + d.delta.dx).clamp(-_width, 0.0);
    final full = -next > _width * 0.5;
    if (full != _full && full) HapticFeedback.mediumImpact();
    setState(() {
      _dx = next;
      _full = full;
    });
  }

  void _end(DragEndDetails d) {
    if (_full) {
      _full = false;
      _animateTo(-_width);
      widget.onDelete();
      return;
    }
    final v = d.primaryVelocity ?? 0;
    final open = v < -300 || (v <= 300 && -_dx > _open / 2);
    if (open) _openTile.value = this;
    _animateTo(open ? -_open : 0);
  }

  void _close() {
    if (_openTile.value == this) _openTile.value = null;
    _animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return LayoutBuilder(builder: (context, box) {
      _width = box.maxWidth;
      final shown = -_dx;
      return Semantics(
        container: true,
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          const CustomSemanticsAction(label: 'Edit'): widget.onEdit,
          const CustomSemanticsAction(label: 'Delete'): widget.onDelete,
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragUpdate: _drag,
          onHorizontalDragEnd: _end,
          child: Stack(children: <Widget>[
            if (shown > 0)
              Positioned.fill(
                child: ExcludeSemantics(
                  child: Row(children: <Widget>[
                    const Spacer(),
                    if (!_full) ...<Widget>[
                      _Btn(
                        width: _button,
                        color: c.surface3,
                        fg: c.text,
                        icon: Icons.edit_rounded,
                        label: 'Edit',
                        onTap: () {
                          _close();
                          widget.onEdit();
                        },
                      ),
                      const SizedBox(width: _gap),
                    ],
                    _Btn(
                      width: _full ? (shown - _gap).clamp(_button, _width) : _button,
                      color: c.danger,
                      fg: c.onBrand,
                      icon: Icons.delete_rounded,
                      label: 'Delete',
                      alignStart: _full,
                      onTap: () {
                        _close();
                        widget.onDelete();
                      },
                    ),
                  ]),
                ),
              ),
            Transform.translate(
              offset: Offset(_dx, 0),
              child: _dx != 0
                  ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close, child: AbsorbPointer(child: widget.child))
                  : widget.child,
            ),
          ]),
        ),
      );
    });
  }
}

class _Btn extends StatelessWidget {
  const _Btn({
    required this.width,
    required this.color,
    required this.fg,
    required this.icon,
    required this.label,
    required this.onTap,
    this.alignStart = false,
  });

  final double width;
  final Color color;
  final Color fg;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(Ld.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(left: alignStart ? Ld.space5 : 0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: alignStart ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 22, color: fg),
                const SizedBox(height: 2),
                Text(label, style: LdType.micro.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Undo bar (screens 2d, 4d, 11c): what happened and Undo, with a thin
/// line running down over 5 seconds. [aboveNav] lifts it over the tab bar.
void showUndoSnack(
  BuildContext context, {
  required String message,
  required Future<void> Function() onUndo,
  String undoneMessage = 'Entry restored',
  bool aboveNav = false,
  IconData icon = Icons.delete_rounded,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final c = context.ld;
  const life = Duration(seconds: 5);
  final bottom = aboveNav ? Ld.sizeTabbar + 18 + Ld.space3 : Ld.space6;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    duration: life,
    behavior: SnackBarBehavior.floating,
    margin: EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, bottom),
    padding: EdgeInsets.zero,
    backgroundColor: c.snack,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
    content: _SnackBody(
      icon: icon,
      message: message,
      life: life,
      onUndo: () async {
        messenger.hideCurrentSnackBar();
        Feel.restored();
        await onUndo();
        messenger.showSnackBar(SnackBar(
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, bottom),
          backgroundColor: c.snack,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
          content: Row(children: <Widget>[
            Icon(Icons.undo_rounded, color: c.snackAction, size: 22),
            const SizedBox(width: Ld.space3),
            Text(undoneMessage, style: LdType.label.copyWith(color: c.onSnack)),
          ]),
        ));
      },
    ),
  ));
}

class _SnackBody extends StatelessWidget {
  const _SnackBody({required this.icon, required this.message, required this.life, required this.onUndo});

  final IconData icon;
  final String message;
  final Duration life;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return SizedBox(
      height: 56,
      child: Stack(children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space2),
          child: Row(children: <Widget>[
            Icon(icon, color: c.snackAction, size: 22),
            const SizedBox(width: Ld.space3),
            Expanded(
              child: Text(message,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.label.copyWith(color: c.onSnack)),
            ),
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(foregroundColor: c.snackAction, minimumSize: const Size(64, 44)),
              child: Text('Undo', style: LdType.label.copyWith(color: c.snackAction, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 1, end: 0),
            duration: life,
            builder: (context, v, _) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: v,
                child: Container(height: 2, color: c.snackAction.withValues(alpha: 0.7)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
