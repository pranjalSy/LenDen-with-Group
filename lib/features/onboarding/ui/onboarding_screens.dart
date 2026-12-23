import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/security_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/pin_pad.dart';
import '../../../shared/widgets/logo_mark.dart';
import '../../../shared/widgets/step_frame.dart';
import '../logic/onboarding_controller.dart';

/// Welcome: what LenDen does, in three lines.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget point(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: Ld.space4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: c.surface3, shape: BoxShape.circle),
              child: Icon(icon, size: 22, color: c.brand),
            ),
            const SizedBox(width: Ld.space3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(title, style: LdType.rowTitle.copyWith(color: c.text)),
                Text(body, style: LdType.caption.copyWith(color: c.textSecondary)),
              ]),
            ),
          ]),
        );
    return StepFrame(
      bottom: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Text(
          'LenDen is for people aged 18 and over, and shows ads from Google. By continuing you agree to the privacy policy.',
          textAlign: TextAlign.center,
          style: LdType.caption.copyWith(color: c.textSecondary),
        ),
        TextButton(
          onPressed: () => context.push('/onboarding/privacy'),
          style: TextButton.styleFrom(foregroundColor: c.brand, textStyle: LdType.label, minimumSize: const Size(48, 48)),
          child: const Text('Read the privacy policy'),
        ),
        PrimaryButton(label: 'Get started', onPressed: () => context.push('/onboarding/name')),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        const SizedBox(height: Ld.space10),
        const BrandMark(),
        const SizedBox(height: Ld.space6),
        Text('Money between friends, sorted.', style: LdType.title.copyWith(fontSize: 34, height: 40 / 34, color: c.text)),
        const SizedBox(height: Ld.space2),
        Text('LenDen keeps a calm, private record of who owes whom.', style: LdType.body.copyWith(color: c.textSecondary)),
        const SizedBox(height: Ld.space6),
        point(Icons.handshake_rounded, 'Track what you lent and borrowed', 'Every friend, one clear balance.'),
        point(Icons.call_split_rounded, 'Split bills with your groups', "Even when someone didn't come."),
        point(Icons.lock_rounded, 'Your entries stay on this phone', 'No account, no cloud.'),
      ]),
    );
  }
}

/// The brand squircle with ₹ (Welcome and splash).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 120});

  final double size;

  @override
  Widget build(BuildContext context) => LogoMark(size: size);
}

/// Step 1: name.
class NameScreen extends ConsumerStatefulWidget {
  const NameScreen({super.key});

  @override
  ConsumerState<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends ConsumerState<NameScreen> {
  late final TextEditingController _name = TextEditingController(text: ref.read(onboardingProvider).name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    final v = _name.text.trim();
    if (v.isEmpty) {
      setState(() => _error = 'Type your name');
      return;
    }
    ref.read(onboardingProvider.notifier).setName(v);
    context.push('/onboarding/pin');
  }

  @override
  Widget build(BuildContext context) {
    return StepFrame(
      step: 1,
      onBack: () => context.pop(),
      bottom: PrimaryButton(label: 'Continue', onPressed: _next),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        const StepHeading(title: 'What should we call you?', body: 'Your name shows on Home and on PDF reports.'),
        const SizedBox(height: Ld.space6),
        LdTextField(
          label: 'Your name',
          controller: _name,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          error: _error,
          onSubmitted: (_) => _next(),
        ),
      ]),
    );
  }
}

/// Step 2: create the PIN, then type it again.
class CreatePinScreen extends ConsumerStatefulWidget {
  const CreatePinScreen({super.key, this.step = 2, this.onDone});

  /// Step number in the bar; null hides the bar (Forgot PIN reuses this).
  final int? step;

  /// Called with the confirmed PIN; default saves it to the onboarding draft.
  final Future<void> Function(String pin)? onDone;

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _first;
  String? _error;
  bool _busy = false;

  Future<void> _completed(String pin) async {
    if (_first == null) {
      setState(() {
        _first = pin;
        _error = null;
      });
      _pad.currentState?.clear();
      return;
    }
    if (pin != _first) {
      setState(() {
        _first = null;
        _error = "PINs didn't match. Try again.";
      });
      _pad.currentState?.clear(shake: true);
      return;
    }
    setState(() => _busy = true);
    if (widget.onDone != null) {
      await widget.onDone!(pin);
      if (mounted) setState(() => _busy = false);
      return;
    }
    ref.read(onboardingProvider.notifier).setPin(pin);
    if (!mounted) return;
    setState(() => _busy = false);
    await context.push('/onboarding/question');
    // Coming back: start fresh.
    if (mounted) {
      setState(() => _first = null);
      _pad.currentState?.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final confirming = _first != null;
    return StepFrame(
      step: widget.step,
      onBack: () {
        if (confirming) {
          setState(() => _first = null);
          _pad.currentState?.clear();
        } else {
          context.pop();
        }
      },
      child: Column(children: <Widget>[
        StepHeading(
          center: true,
          title: confirming ? 'Type it once more' : (widget.onDone == null ? 'Create a 4-digit PIN' : 'Set a new PIN'),
          body: confirming
              ? 'Same 4 digits, to be sure.'
              : (widget.onDone == null
                  ? "You'll use it to open LenDen. Next you'll type it once more."
                  : "Verified. Pick 4 new digits; next you'll type them once more."),
        ),
        SizedBox(
          height: 36,
          child: Center(
            child: _error == null
                ? null
                : Text(_error!, style: LdType.caption.copyWith(color: c.danger), textAlign: TextAlign.center),
          ),
        ),
        PinPad(key: _pad, onCompleted: _completed, enabled: !_busy),
        if (_busy) ...<Widget>[
          const SizedBox(height: Ld.space4),
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.brand)),
        ],
      ]),
    );
  }
}

/// Step 3: security question and its answer (typed twice).
class QuestionScreen extends ConsumerStatefulWidget {
  const QuestionScreen({super.key, this.step = 3, this.onDone, this.onSaved, this.initialQuestion});

  /// Step number in the bar; null hides it (Settings reuses this screen).
  final int? step;

  /// Called with the question and answer; default goes on with onboarding.
  final Future<void> Function(String question, String answer)? onDone;

  /// Runs after [onDone] and the button's tick: close the screen.
  final VoidCallback? onSaved;

  /// The question to start on (Settings: the current one).
  final String? initialQuestion;

  @override
  ConsumerState<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends ConsumerState<QuestionScreen> {
  int _choice = 0; // index in kSecurityQuestions, or -1 for "my own"
  final TextEditingController _own = TextEditingController();
  final TextEditingController _answer = TextEditingController();
  final TextEditingController _again = TextEditingController();
  String? _ownError, _answerError, _againError;
  bool _busy = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuestion;
    if (q != null && q.isNotEmpty) {
      final i = kSecurityQuestions.indexOf(q);
      _choice = i;
      if (i < 0) _own.text = q;
    }
  }

  @override
  void dispose() {
    _own.dispose();
    _answer.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final q = _choice < 0 ? _own.text.trim() : kSecurityQuestions[_choice];
    setState(() {
      _ownError = _choice < 0 && q.isEmpty ? 'Write your question' : null;
      _answerError = _answer.text.trim().isEmpty ? 'Type an answer' : null;
      _againError = _answerError == null && normalize(_again.text) != normalize(_answer.text)
          ? "Answers don't match"
          : null;
    });
    if (_ownError != null || _answerError != null || _againError != null) return;
    if (widget.onDone != null) {
      setState(() => _busy = true);
      try {
        await widget.onDone!(q, _answer.text);
        if (mounted) setState(() => _saved = true);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    ref.read(onboardingProvider.notifier).setQuestion(q, _answer.text);

    setState(() => _busy = true);
    final hasFinger = await ref.read(biometricsProvider).isAvailable();
    if (!mounted) return;
    if (hasFinger) {
      setState(() => _busy = false);
      await context.push('/onboarding/biometric');
    } else {
      // No fingerprint on this phone: skip step 4.
      await ref.read(onboardingProvider.notifier).finish(biometric: false);
    }
  }

  static String normalize(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget radio(int i, String label) => Semantics(
          inMutuallyExclusiveGroup: true,
          checked: _choice == i,
          button: true,
          label: label,
          onTap: () => setState(() => _choice = i),
          excludeSemantics: true,
          child: InkWell(
            onTap: () => setState(() => _choice = i),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Ld.space4),
                child: Row(children: <Widget>[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _choice == i ? c.brand : c.borderControl, width: _choice == i ? 7 : 1.5),
                    ),
                  ),
                  const SizedBox(width: Ld.space3),
                  Expanded(child: Text(label, style: LdType.body.copyWith(color: c.text))),
                ]),
              ),
            ),
          ),
        );
    return StepFrame(
      step: widget.step,
      onBack: () => context.pop(),
      bottom: PrimaryButton(
        label: widget.onDone == null ? 'Continue' : 'Save',
        onPressed: _next,
        busy: _busy,
        done: _saved,
        onDone: widget.onSaved,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        StepHeading(
          title: widget.onDone == null ? 'Pick a security question' : 'Change your security question',
          body: 'If you forget your PIN, the answer lets you set a new one.',
        ),
        const SizedBox(height: Ld.space5),
        LdCard(
          child: Column(children: <Widget>[
            for (var i = 0; i < kSecurityQuestions.length; i++) ...<Widget>[
              if (i > 0) Divider(indent: 52, color: c.hairline),
              radio(i, kSecurityQuestions[i]),
            ],
            Divider(indent: 52, color: c.hairline),
            radio(-1, 'Write my own question'),
          ]),
        ),
        if (_choice < 0) ...<Widget>[
          const SizedBox(height: Ld.space4),
          LdTextField(label: 'Your question', controller: _own, maxLength: 80, error: _ownError),
        ],
        const SizedBox(height: Ld.space4),
        LdTextField(
          label: 'Answer',
          controller: _answer,
          maxLength: 60,
          error: _answerError,
          help: "Capital letters and extra spaces don't matter.",
        ),
        const SizedBox(height: Ld.space4),
        LdTextField(label: 'Answer again', controller: _again, maxLength: 60, error: _againError),
        const SizedBox(height: Ld.space4),
      ]),
    );
  }
}

/// Step 4: fingerprint unlock, or not now.
class BiometricScreen extends ConsumerStatefulWidget {
  const BiometricScreen({super.key});

  @override
  ConsumerState<BiometricScreen> createState() => _BiometricScreenState();
}

class _BiometricScreenState extends ConsumerState<BiometricScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _use() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref.read(biometricsProvider).authenticate('Confirm your fingerprint to unlock LenDen with it');
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = "Fingerprint wasn't confirmed. Try again, or choose Not now.";
      });
      return;
    }
    await ref.read(onboardingProvider.notifier).finish(biometric: true);
  }

  Future<void> _skip() async {
    setState(() => _busy = true);
    await ref.read(onboardingProvider.notifier).finish(biometric: false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return StepFrame(
      step: 4,
      onBack: _busy ? null : () => context.pop(),
      bottom: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        PrimaryButton(label: 'Use fingerprint', icon: Icons.fingerprint_rounded, onPressed: _use, busy: _busy),
        const SizedBox(height: Ld.space3),
        SecondaryButton(label: 'Not now', onPressed: _busy ? null : _skip),
        const SizedBox(height: Ld.space3),
        Text('You can change this anytime in Settings.', style: LdType.caption.copyWith(color: c.textSecondary)),
      ]),
      child: Column(children: <Widget>[
        const SizedBox(height: Ld.space10),
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
          child: Icon(Icons.fingerprint_rounded, size: 60, color: c.brand),
        ),
        const SizedBox(height: Ld.space5),
        const StepHeading(
          center: true,
          title: 'Unlock with your fingerprint?',
          body: 'Faster than typing your PIN. Your fingerprint never leaves this phone; LenDen only gets a yes or no.',
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: Ld.space4),
          Text(_error!, textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.danger)),
        ],
      ]),
    );
  }
}
