import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/auth_service.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../onboarding/ui/onboarding_screens.dart';
import '../logic/lock_logic.dart';

/// Forgot PIN 1: fingerprint (if on), security question, or Reset app.
class ForgotPinScreen extends ConsumerStatefulWidget {
  const ForgotPinScreen({super.key});

  @override
  ConsumerState<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends ConsumerState<ForgotPinScreen> {
  bool _finger = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    () async {
      final on = ref.read(appSettingsProvider).biometricEnabled;
      final ok = on && await ref.read(biometricsProvider).isAvailable();
      if (mounted) setState(() => _finger = ok);
    }();
  }

  Future<void> _useFinger() async {
    final ok = await ref.read(biometricsProvider).authenticate('Confirm it is you to set a new PIN');
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = "Fingerprint wasn't confirmed.");
      return;
    }
    ref.read(pinResetGateProvider.notifier).allow();
    unawaited(context.push('/lock/forgot/new-pin'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final question = ref.watch(appSettingsProvider.select((s) => s.securityQuestion));
    Widget row(IconData icon, String title, String sub, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
              child: Row(children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, size: 20, color: c.text),
                ),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Text(title, style: LdType.rowTitle.copyWith(color: c.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.caption.copyWith(color: c.textSecondary)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: c.textSecondary),
              ]),
            ),
          ),
        );
    return StepFrame(
      onBack: () => context.pop(),
      bottom: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
        Text('Neither works?', style: LdType.caption.copyWith(color: c.textSecondary)),
        TextButton(
          onPressed: () => context.push('/lock/forgot/reset'),
          style: TextButton.styleFrom(foregroundColor: c.danger, textStyle: LdType.label, minimumSize: const Size(48, 48)),
          child: const Text('Reset app'),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        const StepHeading(title: 'Forgot your PIN?', body: "Your data is safe. Prove it's you, then set a new PIN."),
        const SizedBox(height: Ld.space6),
        LdCard(
          child: Column(children: <Widget>[
            if (_finger) ...<Widget>[
              row(Icons.fingerprint_rounded, 'Use fingerprint', 'Quickest way back in', _useFinger),
              Divider(indent: 64, color: c.hairline),
            ],
            row(Icons.help_outline_rounded, 'Answer security question', question, () => context.push('/lock/forgot/answer')),
          ]),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: Ld.space3),
          Text(_error!, style: LdType.caption.copyWith(color: c.danger)),
        ],
      ]),
    );
  }
}

/// Forgot PIN 2: the saved question and one answer field.
class ForgotAnswerScreen extends ConsumerStatefulWidget {
  const ForgotAnswerScreen({super.key});

  @override
  ConsumerState<ForgotAnswerScreen> createState() => _ForgotAnswerScreenState();
}

class _ForgotAnswerScreenState extends ConsumerState<ForgotAnswerScreen> {
  final TextEditingController _answer = TextEditingController();
  String? _error;
  bool _busy = false;
  DateTime? _until;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    () async {
      final until = await ref.read(authServiceProvider).answerLockedUntil();
      if (until != null && mounted) _wait(until);
    }();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _answer.dispose();
    super.dispose();
  }

  void _wait(DateTime until) {
    _tick?.cancel();
    setState(() => _until = until);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final done = !ref.read(clockProvider)().isBefore(until);
      setState(() {
        if (done) {
          _until = null;
          _error = null;
          _tick?.cancel();
        }
      });
    });
  }

  Future<void> _check() async {
    if (_answer.text.trim().isEmpty) {
      setState(() => _error = 'Type your answer');
      return;
    }
    setState(() => _busy = true);
    final r = await ref.read(authServiceProvider).checkAnswer(_answer.text);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case CheckOk():
        ref.read(pinResetGateProvider.notifier).allow();
        context.pushReplacement('/lock/forgot/new-pin');
      case CheckWrong(:final triesLeft):
        setState(() => _error = "That's not it. ${triesLeft == 1 ? '1 try' : '$triesLeft tries'} left.");
      case CheckLocked(:final until):
        _wait(until);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final question = ref.watch(appSettingsProvider.select((s) => s.securityQuestion));
    final waiting = _until != null;
    final left = waiting ? _until!.difference(ref.read(clockProvider)()) : Duration.zero;
    return StepFrame(
      onBack: () => context.pop(),
      bottom: PrimaryButton(label: 'Continue', onPressed: waiting ? null : _check, busy: _busy),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        const StepHeading(title: 'Answer your security question'),
        const SizedBox(height: Ld.space5),
        LdCard(
          padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
          child: SizedBox(
            width: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text('Your question', style: LdType.caption.copyWith(color: c.textSecondary)),
              Text(question, style: LdType.rowTitle.copyWith(color: c.text)),
            ]),
          ),
        ),
        const SizedBox(height: Ld.space5),
        LdTextField(
          label: 'Answer',
          controller: _answer,
          autofocus: true,
          error: waiting ? 'Too many wrong answers. Try again in ${formatWait(left)}.' : _error,
          help: "Capital letters and extra spaces don't matter.",
          onSubmitted: (_) => waiting ? null : _check(),
        ),
      ]),
    );
  }
}

/// Forgot PIN 3: set a new PIN (only after the fingerprint or the right answer).
class ResetPinScreen extends ConsumerWidget {
  const ResetPinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CreatePinScreen(
      step: null,
      onDone: (pin) async {
        await ref.read(authServiceProvider).setPin(pin);
        ref.read(pinResetGateProvider.notifier).close();
        ref.read(lockProvider.notifier).unlock();
      },
    );
  }
}

/// Forgot PIN 4: the last way out. Deletes everything on this phone.
class ResetAppScreen extends ConsumerStatefulWidget {
  const ResetAppScreen({super.key});

  @override
  ConsumerState<ResetAppScreen> createState() => _ResetAppScreenState();
}

class _ResetAppScreenState extends ConsumerState<ResetAppScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget item(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: Ld.space3),
          child: Row(children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.dangerTint, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: c.danger),
            ),
            const SizedBox(width: Ld.space3),
            Expanded(child: Text(text, style: LdType.body.copyWith(color: c.text))),
          ]),
        );
    return StepFrame(
      onBack: _busy ? null : () => context.pop(),
      bottom: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        SecondaryButton(
          label: _busy ? 'Deleting…' : 'Delete everything and reset',
          danger: true,
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await ref.read(appResetProvider)();
                },
        ),
        const SizedBox(height: Ld.space3),
        SecondaryButton(label: 'Go back', onPressed: _busy ? null : () => context.pop()),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(color: c.dangerTint, shape: BoxShape.circle),
          child: Icon(Icons.warning_amber_rounded, size: 48, color: c.danger),
        ),
        const SizedBox(height: Ld.space5),
        const StepHeading(
          title: 'Reset LenDen?',
          body: 'LenDen has no server, so nobody can recover your PIN. Resetting deletes everything on this phone:',
        ),
        const SizedBox(height: Ld.space5),
        item(Icons.receipt_long_rounded, 'All entries and balances'),
        item(Icons.group_rounded, 'All people and groups'),
        item(Icons.pin_rounded, 'Your PIN, name and settings'),
        const SizedBox(height: Ld.space2),
        Text('This cannot be undone.', style: LdType.caption.copyWith(color: c.danger, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
