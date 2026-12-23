import 'package:flutter/material.dart';

import '../../core/feel.dart';
import '../../core/theme/app_theme.dart';
import 'ld_card.dart';

/// The frame for onboarding and Forgot PIN screens: optional back button and
/// step bar on top, the content, and the bottom button area.
class StepFrame extends StatelessWidget {
  const StepFrame({
    super.key,
    required this.child,
    this.step,
    this.steps = 4,
    this.onBack,
    this.bottom,
    this.scroll = true,
  });

  /// 1-based step for the step bar; null hides it.
  final int? step;
  final int steps;
  final VoidCallback? onBack;
  final Widget child;
  final Widget? bottom;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final showTop = onBack != null || step != null;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Ld.space5),
      child: child,
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            if (showTop)
              Padding(
                padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, 0),
                child: SizedBox(
                  height: Ld.sizeTouch,
                  child: Row(children: <Widget>[
                    if (onBack != null) ...<Widget>[
                      LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: onBack),
                      const SizedBox(width: Ld.space3),
                    ],
                    if (step != null) ...<Widget>[
                      Expanded(
                        child: Semantics(
                          label: 'Step $step of $steps',
                          excludeSemantics: true,
                          child: Row(children: <Widget>[
                            for (var i = 0; i < steps; i++) ...<Widget>[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: i < step! ? c.brand : c.surface3,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ],
                          ]),
                        ),
                      ),
                      const SizedBox(width: Ld.space3),
                      Text('$step/$steps', style: LdType.caption.copyWith(color: c.textSecondary)),
                    ] else
                      const Spacer(),
                  ]),
                ),
              ),
            Expanded(
              child: scroll
                  ? SingleChildScrollView(padding: const EdgeInsets.only(top: Ld.space5), child: content)
                  : Padding(padding: const EdgeInsets.only(top: Ld.space5), child: content),
            ),
            if (bottom != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, Ld.space6),
                child: bottom,
              ),
          ],
        ),
      ),
    );
  }
}

/// Screen title + one line of help, the onboarding way.
class StepHeading extends StatelessWidget {
  const StepHeading({super.key, required this.title, this.body, this.center = false});

  final String title;
  final String? body;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final align = center ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(header: true, child: Text(title, textAlign: align, style: LdType.title.copyWith(color: c.text))),
        if (body != null) ...<Widget>[
          const SizedBox(height: Ld.space2),
          Text(body!, textAlign: align, style: LdType.body.copyWith(color: c.textSecondary)),
        ],
      ],
    );
  }
}

/// The big primary button at the bottom.
///
/// While [busy] it shrinks into a round button with a spinner; when [done]
/// turns true the spinner becomes a tick that pops in, and [onDone] runs once
/// the tick has been seen (about half a second), e.g. to close the form. The
/// button itself is the progress, so nothing else jumps on screen.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.busy = false,
    this.done = false,
    this.onDone,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  /// Shows the success tick, then calls [onDone].
  final bool done;
  final VoidCallback? onDone;

  /// Fill colour; the brand green when null. The entry form passes the
  /// direction colour (get or owe).
  final Color? color;

  /// Width and content change; the tick pops in, then holds.
  static const Duration morph = Duration(milliseconds: 220);
  static const Duration tick = Duration(milliseconds: 520);

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton>
    with SingleTickerProviderStateMixin {
  // Made in initState, not lazily: a lazy one would first be created in
  // dispose(), when the element can no longer look up TickerMode.
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(vsync: this, duration: PrimaryButton.tick)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) _afterTick(context, widget.onDone);
      });
    if (widget.done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startTick();
      });
    }
  }

  @override
  void didUpdateWidget(PrimaryButton old) {
    super.didUpdateWidget(old);
    if (widget.done && !old.done) _startTick();
    if (!widget.done && old.done) _tick.reset();
  }

  void _startTick() {
    Feel.saved();
    if (MediaQuery.disableAnimationsOf(context)) {
      // Reaching 1 calls onDone (the status listener), so only once; after
      // this frame, because onDone closes the page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tick.value = 1;
      });
    } else {
      _tick.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final w = widget;
    final fill = w.color ?? c.brand;
    final round = w.busy || w.done;
    final still = MediaQuery.disableAnimationsOf(context);
    final Widget content;
    if (w.done) {
      content = ScaleTransition(
        key: const ValueKey<String>('done'),
        // Pops in over the first 60%, then holds so it is seen.
        scale: _tick.drive(
          CurveTween(curve: const Interval(0, 0.6, curve: Curves.easeOutBack)),
        ),
        child: Icon(Icons.check_rounded, size: 26, color: c.onBrand),
      );
    } else if (w.busy) {
      content = SizedBox(
        key: const ValueKey<String>('busy'),
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: c.onBrand),
      );
    } else {
      content = Row(
        key: const ValueKey<String>('label'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (w.icon != null) ...<Widget>[
            Icon(w.icon, size: 20),
            const SizedBox(width: Ld.space2),
          ],
          Flexible(
            child: Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      );
    }
    return Semantics(
      label: w.done ? 'Saved' : (w.busy ? 'Saving' : null),
      liveRegion: w.done,
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: AnimatedContainer(
            duration: still ? Duration.zero : PrimaryButton.morph,
            curve: Curves.easeOutCubic,
            width: round ? Ld.sizeControl : box.maxWidth,
            height: Ld.sizeControl,
            child: IgnorePointer(
              ignoring: round,
              child: FilledButton(
                // Stays enabled-looking while it works: the round button is the progress.
                onPressed: round ? () {} : w.onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: w.color,
                  foregroundColor: w.color == null ? null : c.onBrand,
                  disabledBackgroundColor: fill.withValues(
                    alpha: Ld.opacityDisabled,
                  ),
                  disabledForegroundColor: c.onBrand,
                  padding: round ? EdgeInsets.zero : null,
                  minimumSize: round
                      ? const Size(Ld.sizeControl, Ld.sizeControl)
                      : null,
                ),
                // The label leaves at once and is clipped to the pill, so it
                // never spills over the spinner or tick while the button shrinks.
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    reverseDuration: Duration.zero,
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs [onDone], unless the form was closed by hand while the tick showed:
/// closing it again would close the page below.
void _afterTick(BuildContext context, VoidCallback? onDone) {
  if (ModalRoute.isCurrentOf(context) ?? true) onDone?.call();
}

/// "Save" in a form's top bar: the same steps as [PrimaryButton], in the space
/// of the word. A spinner while [busy], then a tick that pops in, then
/// [onDone].
class SaveAction extends StatefulWidget {
  const SaveAction({super.key, this.onPressed, this.busy = false, this.done = false, this.onDone});

  final VoidCallback? onPressed;
  final bool busy;
  final bool done;
  final VoidCallback? onDone;

  @override
  State<SaveAction> createState() => _SaveActionState();
}

class _SaveActionState extends State<SaveAction> with SingleTickerProviderStateMixin {
  late final AnimationController _tick;

  @override
  void initState() {
    super.initState();
    _tick = AnimationController(vsync: this, duration: PrimaryButton.tick)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) _afterTick(context, widget.onDone);
      });
  }

  @override
  void didUpdateWidget(SaveAction old) {
    super.didUpdateWidget(old);
    if (!widget.done || old.done) return;
    Feel.saved();
    if (MediaQuery.disableAnimationsOf(context)) {
      // After this frame, because onDone closes the page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tick.value = 1;
      });
    } else {
      _tick.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final w = widget;
    final Widget? mark = w.done
        ? ScaleTransition(
            scale: _tick.drive(CurveTween(curve: const Interval(0, 0.6, curve: Curves.easeOutBack))),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 20, color: c.onBrand),
            ),
          )
        : w.busy
        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.brand))
        : null;
    return Semantics(
      label: w.done ? 'Saved' : (w.busy ? 'Saving' : null),
      liveRegion: w.done,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          // Keeps its place, so the title beside it doesn't move.
          Visibility.maintain(
            visible: mark == null,
            child: TextButton(
              onPressed: mark == null ? w.onPressed : null,
              style: TextButton.styleFrom(foregroundColor: c.brand, minimumSize: const Size(44, 44)),
              child: Text('Save', style: LdType.label.copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
          ?mark,
        ],
      ),
    );
  }
}

/// The quiet grey button ("Not now", "Go back").
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, this.onPressed, this.danger = false, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return SizedBox(
      width: double.infinity,
      height: Ld.sizeControl,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: danger ? c.danger : c.surface3,
          foregroundColor: danger ? c.onBrand : c.text,
        ),
        child: icon == null
            ? Text(label)
            : Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Icon(icon, size: 20),
                const SizedBox(width: Ld.space2),
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ]),
      ),
    );
  }
}

/// A filled text field in the LenDen style.
class LdTextField extends StatelessWidget {
  const LdTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.help,
    this.error,
    this.maxLength,
    this.autofocus = false,
    this.onSubmitted,
    this.textCapitalization = TextCapitalization.sentences,
    this.obscure = false,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? help;
  final String? error;
  final int? maxLength;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization textCapitalization;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    OutlineInputBorder border(Color color, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Ld.radiusChip),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: color, width: w),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: LdType.label.copyWith(color: c.textSecondary)),
        const SizedBox(height: Ld.space2),
        TextField(
          controller: controller,
          autofocus: autofocus,
          maxLength: maxLength,
          obscureText: obscure,
          textCapitalization: textCapitalization,
          onSubmitted: onSubmitted,
          style: LdType.body.copyWith(color: c.text),
          cursorColor: c.brand,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: LdType.body.copyWith(color: c.textTertiary),
            filled: true,
            fillColor: c.surface3,
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: 16),
            border: border(c.brand, 0),
            enabledBorder: border(c.danger, error == null ? 0 : 2),
            focusedBorder: border(error == null ? c.brand : c.danger, 2),
          ),
        ),
        if (error != null) ...<Widget>[
          const SizedBox(height: Ld.space2),
          Row(children: <Widget>[
            Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
            const SizedBox(width: Ld.space1),
            Expanded(child: Text(error!, style: LdType.caption.copyWith(color: c.danger))),
          ]),
        ] else if (help != null) ...<Widget>[
          const SizedBox(height: Ld.space2),
          Text(help!, style: LdType.caption.copyWith(color: c.textSecondary)),
        ],
      ],
    );
  }
}
