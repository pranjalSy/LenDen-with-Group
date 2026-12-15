import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/router/app_router.dart';
import 'package:lenden/core/security/auth_service.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/core/settings/app_settings.dart';

import '../helpers.dart';

void main() {
  group('route guard', () {
    const fresh = RouteGuardState(onboardingDone: false, locked: false, pinResetAllowed: false);
    const locked = RouteGuardState(onboardingDone: true, locked: true, pinResetAllowed: false);
    const open = RouteGuardState(onboardingDone: true, locked: false, pinResetAllowed: false);

    test('first launch goes to onboarding', () {
      expect(guard(fresh, '/home'), '/onboarding/welcome');
      expect(guard(fresh, '/onboarding/pin'), isNull);
      expect(guard(fresh, '/lock'), '/onboarding/welcome');
    });

    test('locked app shows only the lock and Forgot PIN', () {
      expect(guard(locked, '/home'), '/lock');
      expect(guard(locked, '/settings'), '/lock');
      expect(guard(locked, '/lock/forgot/answer'), isNull);
      expect(guard(locked, '/onboarding/welcome'), '/lock');
    });

    test('Set a new PIN needs the fingerprint or the right answer first', () {
      expect(guard(locked, '/lock/forgot/new-pin'), '/lock/forgot');
      const allowed = RouteGuardState(onboardingDone: true, locked: true, pinResetAllowed: true);
      expect(guard(allowed, '/lock/forgot/new-pin'), isNull);
    });

    test('unlocked app never goes back to lock or onboarding', () {
      expect(guard(open, '/lock'), '/home');
      expect(guard(open, '/onboarding/name'), '/home');
      expect(guard(open, '/groups'), isNull);
    });
  });

  testWidgets('onboarding: name, PIN twice, question, fingerprint, then Home', (t) async {
    final env = TestEnv();
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    expect(find.text('Money between friends, sorted.'), findsOneWidget);

    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Type your name'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Aarav');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();

    expect(find.text('Create a 4-digit PIN'), findsOneWidget);
    await typePin(t, '4821');
    expect(find.text('Type it once more'), findsOneWidget);
    await typePin(t, '1111');
    expect(find.text("PINs didn't match. Try again."), findsOneWidget);
    await typePin(t, '4821');
    await typePin(t, '4821');

    expect(find.text('Pick a security question'), findsOneWidget);
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), "St. Xavier's");
    await t.enterText(fields.at(1), "st. xavier's");
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();

    expect(find.text('Unlock with your fingerprint?'), findsOneWidget);
    await t.tap(find.text('Use fingerprint'));
    await t.pumpAndSettle();

    // Home, unlocked, and everything saved.
    expect(find.text('LenDen'), findsOneWidget);
    expect(env.bio.prompts, 1);
    final saved = await SettingsRepository(env.db).load();
    expect(saved.onboardingDone, isTrue);
    expect(saved.userName, 'Aarav');
    expect(saved.securityQuestion, "Your first school's name");
    expect(saved.biometricEnabled, isTrue);
    expect(env.store.values.containsKey('pin_hash'), isTrue);
    final auth = env.container(t).read(authServiceProvider);
    expect(await auth.checkPin('4821'), isA<CheckOk>());
    expect(await auth.checkAnswer("ST. XAVIER'S"), isA<CheckOk>());
    await env.done(t);
  });

  testWidgets('no fingerprint on the phone: step 4 is skipped', (t) async {
    final env = TestEnv(fingerprint: false);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Neha');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await typePin(t, '1357');
    await typePin(t, '1357');
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'blue');
    await t.enterText(fields.at(1), 'blue');
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Unlock with your fingerprint?'), findsNothing);
    expect(find.text('LenDen'), findsOneWidget);
    expect((await SettingsRepository(env.db).load()).biometricEnabled, isFalse);
    await env.done(t);
  });

  testWidgets('lock: wrong PIN counts down, right PIN opens Home', (t) async {
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    await env.container(t).read(authServiceProvider).setPin('4821');

    expect(find.text('Welcome back, Aarav'), findsOneWidget);
    await typePin(t, '0000');
    expect(find.text('Wrong PIN. 4 tries left.'), findsOneWidget);
    await typePin(t, '4821');
    expect(find.text('LenDen'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('lock: 5 wrong PINs wait 30 seconds', (t) async {
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    await env.container(t).read(authServiceProvider).setPin('4821');
    for (var i = 0; i < 5; i++) {
      await typePin(t, '0000');
    }
    expect(find.textContaining('Too many wrong tries. Try again in 0:30'), findsOneWidget);

    env.now = env.now.add(const Duration(seconds: 31));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Enter your PIN'), findsOneWidget);
    await typePin(t, '4821');
    expect(find.text('LenDen'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('fingerprint on: the lock asks for it and opens', (t) async {
    final env = TestEnv(settings: onboarded.copyWith(biometricEnabled: true));
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    expect(env.bio.prompts, 1);
    expect(find.text('LenDen'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('Forgot PIN: right answer, new PIN, then the new PIN works', (t) async {
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    final auth = env.container(t).read(authServiceProvider);
    await auth.setPin('4821');
    await auth.setAnswer("St. Xavier's");

    await t.tap(find.text('Forgot PIN?'));
    await t.pumpAndSettle();
    expect(find.text('Use fingerprint'), findsNothing); // fingerprint is off
    await t.tap(find.text('Answer security question'));
    await t.pumpAndSettle();
    expect(find.text("Your first school's name"), findsOneWidget);

    await t.enterText(find.byType(TextField), 'wrong');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text("That's not it. 4 tries left."), findsOneWidget);

    await t.enterText(find.byType(TextField), "  st. XAVIER'S ");
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Set a new PIN'), findsOneWidget);
    await typePin(t, '2468');
    await typePin(t, '2468');
    expect(find.text('LenDen'), findsOneWidget);
    expect(await auth.checkPin('2468'), isA<CheckOk>());
    expect(await auth.checkPin('4821'), isA<CheckWrong>());
    await env.done(t);
  });

  testWidgets('Reset app asks once more, then resets', (t) async {
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    await t.tap(find.text('Forgot PIN?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Reset app'));
    await t.pumpAndSettle();
    expect(find.text('Reset LenDen?'), findsOneWidget);
    await t.tap(find.text('Go back'));
    await t.pumpAndSettle();
    expect(env.resets, 0);
    await t.tap(find.text('Reset app'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete everything and reset'));
    await t.pumpAndSettle();
    expect(env.resets, 1);
    await env.done(t);
  });

  testWidgets('back from the background after 60 seconds locks again', (t) async {
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    final lock = env.container(t).read(lockProvider.notifier);
    lock.unlock();
    await t.pumpAndSettle();
    expect(find.text('LenDen'), findsOneWidget);

    lock.onLifecycle(AppLifecycleState.paused);
    env.now = env.now.add(const Duration(seconds: 30));
    lock.onLifecycle(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('LenDen'), findsOneWidget);

    lock.onLifecycle(AppLifecycleState.paused);
    env.now = env.now.add(const Duration(seconds: 61));
    lock.onLifecycle(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.textContaining('Welcome back'), findsOneWidget);
    await env.done(t);
  });
}
