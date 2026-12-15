import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';

/// What the user has entered so far. Nothing is saved until the last step.
@immutable
class OnboardingDraft {
  const OnboardingDraft({this.name = '', this.pin = '', this.question = '', this.answer = ''});

  final String name;
  final String pin;
  final String question;
  final String answer;

  OnboardingDraft copyWith({String? name, String? pin, String? question, String? answer}) => OnboardingDraft(
        name: name ?? this.name,
        pin: pin ?? this.pin,
        question: question ?? this.question,
        answer: answer ?? this.answer,
      );
}

/// The default security questions (TRD "Technical decisions").
const List<String> kSecurityQuestions = <String>[
  "Your first school's name",
  "Your childhood friend's name",
  "Your mother's birth city",
  'Your first bike or car',
  "Your favourite teacher's name",
];

class OnboardingController extends Notifier<OnboardingDraft> {
  @override
  OnboardingDraft build() => const OnboardingDraft();

  void setName(String v) => state = state.copyWith(name: v.trim());
  void setPin(String v) => state = state.copyWith(pin: v);
  void setQuestion(String q, String answer) => state = state.copyWith(question: q.trim(), answer: answer);

  /// Saves the PIN and answer hashes, then the settings, and opens the app.
  /// Secrets are written first, so a crash never leaves "done" without a PIN.
  Future<void> finish({required bool biometric}) async {
    final d = state;
    final auth = ref.read(authServiceProvider);
    await auth.setPin(d.pin);
    await auth.setAnswer(d.answer);
    await ref.read(appSettingsProvider.notifier).update(
          (s) => s.copyWith(
            userName: d.name,
            securityQuestion: d.question,
            biometricEnabled: biometric,
            onboardingDone: true,
          ),
        );
    ref.read(lockProvider.notifier).unlock();
    state = const OnboardingDraft();
  }
}

final onboardingProvider = NotifierProvider<OnboardingController, OnboardingDraft>(OnboardingController.new);
