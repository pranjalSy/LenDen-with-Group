import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/auth_service.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/pin_pad.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lock/logic/lock_logic.dart';
import '../../onboarding/ui/onboarding_screens.dart';

/// Asks for the current PIN before a sensitive change. Wrong PINs count
/// towards the same 5-tries wait as the lock screen.
class ConfirmPinView extends ConsumerStatefulWidget {
  const ConfirmPinView({super.key, required this.title, required this.body, required this.onVerified});

  final String title;
  final String body;
  final VoidCallback onVerified;

  @override
  ConsumerState<ConfirmPinView> createState() => _ConfirmPinViewState();
}

class _ConfirmPinViewState extends ConsumerState<ConfirmPinView> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _message;
  DateTime? _until;
  Timer? _tick;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    ref.read(authServiceProvider).pinLockedUntil().then((u) {
      if (u != null && mounted) _wait(u);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _wait(DateTime until) {
    setState(() => _until = until);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!ref.read(clockProvider)().isBefore(until)) {
        _tick?.cancel();
        setState(() {
          _until = null;
          _message = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _check(String pin) async {
    setState(() => _checking = true);
    final r = await ref.read(authServiceProvider).checkPin(pin);
    if (!mounted) return;
    setState(() => _checking = false);
    switch (r) {
      case CheckOk():
        widget.onVerified();
      case CheckWrong(:final triesLeft):
        setState(() => _message = triesLeft == 1 ? 'Wrong PIN. 1 try left.' : 'Wrong PIN. $triesLeft tries left.');
        _pad.currentState?.clear(shake: true);
      case CheckLocked(:final until):
        _pad.currentState?.clear(shake: true);
        _wait(until);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final waiting = _until != null;
    final status = waiting
        ? 'Too many wrong tries. Try again in ${formatWait(_until!.difference(ref.read(clockProvider)()))}.'
        : _message;
    return StepFrame(
      onBack: () => context.pop(),
      child: Column(children: <Widget>[
        StepHeading(center: true, title: widget.title, body: widget.body),
        SizedBox(
          height: 36,
          child: Center(
            child: status == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(status,
                        textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.danger)),
                  ),
          ),
        ),
        PinPad(key: _pad, onCompleted: _check, enabled: !waiting && !_checking),
      ]),
    );
  }
}

void _snack(BuildContext context, String text) {
  final c = context.ld;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, Ld.sizeTabbar + 18 + Ld.space3),
    backgroundColor: c.snack,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
    content: Row(children: <Widget>[
      Icon(Icons.check_circle_rounded, color: c.snackAction, size: 22),
      const SizedBox(width: Ld.space3),
      Expanded(child: Text(text, style: LdType.label.copyWith(color: c.onSnack))),
    ]),
  ));
}

/// Settings › Change PIN: the current PIN, then a new one twice.
class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  bool _verified = false;

  @override
  Widget build(BuildContext context) {
    if (!_verified) {
      return ConfirmPinView(
        title: 'Enter your current PIN',
        body: 'Then you can pick a new one.',
        onVerified: () => setState(() => _verified = true),
      );
    }
    return CreatePinScreen(
      step: null,
      onDone: (pin) async {
        await ref.read(authServiceProvider).setPin(pin);
        if (!context.mounted) return;
        _snack(context, 'PIN changed');
        context.pop();
      },
    );
  }
}

/// Settings › Security question: the PIN, then a new question and answer.
class ChangeQuestionScreen extends ConsumerStatefulWidget {
  const ChangeQuestionScreen({super.key});

  @override
  ConsumerState<ChangeQuestionScreen> createState() => _ChangeQuestionScreenState();
}

class _ChangeQuestionScreenState extends ConsumerState<ChangeQuestionScreen> {
  bool _verified = false;

  @override
  Widget build(BuildContext context) {
    if (!_verified) {
      return ConfirmPinView(
        title: 'Enter your PIN',
        body: 'Then you can change your security question.',
        onVerified: () => setState(() => _verified = true),
      );
    }
    return QuestionScreen(
      step: null,
      initialQuestion: ref.read(appSettingsProvider).securityQuestion,
      onDone: (question, answer) async {
        await ref.read(authServiceProvider).setAnswer(answer);
        await ref.read(appSettingsProvider.notifier).setSecurityQuestion(question);
        if (!context.mounted) return;
        _snack(context, 'Security question changed');
        context.pop();
      },
    );
  }
}

/// Settings › Delete all data: the PIN, then two confirmations, then
/// everything on this phone is wiped and the app starts again.
class DeleteAllScreen extends ConsumerWidget {
  const DeleteAllScreen({super.key});

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final c = context.ld;
    Future<bool> ask(String title, String body, String action) async =>
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: Icon(Icons.warning_amber_rounded, color: c.danger),
            title: Text(title),
            content: Text(body),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: c.danger),
                child: Text(action),
              ),
            ],
          ),
        ) ==
        true;
    final first = await ask(
      'Delete all data?',
      'Every friend, entry, bill and group, your PIN and settings are deleted from this phone.',
      'Continue',
    );
    if (!first || !context.mounted) {
      if (context.mounted) context.pop();
      return;
    }
    final second = await ask('Are you sure?', "This can't be undone. LenDen will start fresh.", 'Delete everything');
    if (!context.mounted) return;
    if (!second) {
      context.pop();
      return;
    }
    await ref.read(appResetProvider)();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ConfirmPinView(
      title: 'Enter your PIN',
      body: 'To delete all data on this phone.',
      onVerified: () => _confirm(context, ref),
    );
  }
}
