import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/security/auth_service.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/core/settings/app_settings.dart';

import '../helpers.dart';
import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show openApp, settle;

/// Opens Settings with PIN 1234 and answer "Sunrise" saved.
Future<TestEnv> openSettings(WidgetTester t) async {
  phone(t);
  final env = await openApp(t);
  final auth = env.container(t).read(authServiceProvider);
  await t.runAsync(() async {
    await auth.setPin('1234');
    await auth.setAnswer('Sunrise');
  });
  await t.tap(find.bySemanticsLabel('Settings'));
  await settle(t);
  return env;
}

Future<void> tapRow(WidgetTester t, String label) async {
  final f = find.bySemanticsLabel(RegExp('^$label'));
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await t.pumpAndSettle();
  await t.tap(f);
  await settle(t);
}

void main() {
  testWidgets('change your name from the profile card', (t) async {
    final env = await openSettings(t);
    expect(find.text('Aarav'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Change your name'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '  Pranjal   P ');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Pranjal P'), findsOneWidget);
    expect(env.container(t).read(appSettingsProvider).userName, 'Pranjal P');
    await env.done(t);
  });

  testWidgets('Change PIN: the current PIN first, then the new one twice', (t) async {
    final env = await openSettings(t);
    await tapRow(t, 'Change PIN');
    expect(find.text('Enter your current PIN'), findsOneWidget);
    await typePin(t, '9999');
    await settle(t);
    expect(find.text('Wrong PIN. 4 tries left.'), findsOneWidget);
    await typePin(t, '1234');
    await settle(t);
    expect(find.text('Set a new PIN'), findsOneWidget);
    await typePin(t, '5678');
    await typePin(t, '5678');
    await settle(t);
    expect(find.text('PIN changed'), findsOneWidget);
    final auth = env.container(t).read(authServiceProvider);
    expect(await t.runAsync(() => auth.checkPin('5678')), isA<CheckOk>());
    await t.pump(const Duration(seconds: 5));
    await env.done(t);
  });

  testWidgets('Security question: the PIN, then a new question and answer', (t) async {
    final env = await openSettings(t);
    await tapRow(t, 'Security question');
    await typePin(t, '1234');
    await settle(t);
    expect(find.text('Change your security question'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Your first bike or car'));
    await t.enterText(find.byType(TextField).at(0), 'Splendor');
    await t.enterText(find.byType(TextField).at(1), 'splendor ');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Security question changed'), findsOneWidget);
    expect(env.container(t).read(appSettingsProvider).securityQuestion, 'Your first bike or car');
    final auth = env.container(t).read(authServiceProvider);
    expect(await t.runAsync(() => auth.checkAnswer('SPLENDOR')), isA<CheckOk>());
    await t.pump(const Duration(seconds: 5));
    await env.done(t);
  });

  testWidgets('fingerprint switch asks for the finger before turning on', (t) async {
    final env = await openSettings(t);
    await tapRow(t, 'Unlock with fingerprint');
    expect(env.bio.prompts, 1);
    expect(env.container(t).read(appSettingsProvider).biometricEnabled, isTrue);
    await tapRow(t, 'Unlock with fingerprint');
    expect(env.container(t).read(appSettingsProvider).biometricEnabled, isFalse);
    expect(env.bio.prompts, 1, reason: 'turning off needs no finger');
    await env.done(t);
  });

  testWidgets('Delete all data: PIN, then two confirmations; cancel keeps everything', (t) async {
    final env = await openSettings(t);
    await tapRow(t, 'Delete all data');
    await typePin(t, '1234');
    await settle(t);
    expect(find.text('Delete all data?'), findsOneWidget);
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.text('Are you sure?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(env.resets, 0);

    await tapRow(t, 'Delete all data');
    await typePin(t, '1234');
    await settle(t);
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.tap(find.text('Delete everything'));
    await settle(t);
    expect(env.resets, 1);
    await env.done(t);
  });
}
