import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/features/settings/ui/privacy_screen.dart';

import '../helpers.dart';
import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show settle;
import 'settings_test.dart' show openSettings, tapRow;

void main() {
  // A file loaded in one test never finishes loading in the next.
  setUp(rootBundle.clear);

  test('the policy is read into headings and paragraphs; a section with a blank is left out', () {
    final b = parsePolicy('# Title\n\nOne\nline [here](https://a.b).\n\n## Gone\n\nMail: [your email]\n\n## Kept\n\nYes.');
    expect(b, <PolicyBlock>[
      (heading: true, text: 'Title'),
      (heading: false, text: 'One line here (https://a.b).'),
      (heading: true, text: 'Kept'),
      (heading: false, text: 'Yes.'),
    ]);
  });

  test('no advertising ID: the ads SDK permission is taken out', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final p in <String>['gms.permission.AD_ID', 'ACCESS_ADSERVICES_AD_ID', 'ACCESS_ADSERVICES_TOPICS']) {
      expect(m, contains(RegExp('$p" tools:node="remove"')));
    }
  });

  testWidgets('first launch: the policy can be read before starting', (t) async {
    phone(t);
    final env = TestEnv();
    await t.pumpWidget(env.app());
    await settle(t);
    await t.tap(find.text('Read the privacy policy'));
    await settle(t);
    expect(find.text('What stays on your phone'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    expect(find.text('Get started'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('first launch fits a small phone with large text', (t) async {
    phone(t);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final env = TestEnv();
    await t.pumpWidget(env.app());
    await settle(t);
    expect(find.text('Get started').hitTestable(), findsOneWidget);
    await env.done(t);
  });

  testWidgets('Settings › Privacy policy and Open source licences', (t) async {
    final env = await openSettings(t);
    await tapRow(t, 'Privacy policy');
    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('Contact'), findsOneWidget, reason: 'left out while the email is blank');
    expect(find.textContaining('['), findsNothing, reason: 'nothing left to fill in is shown');
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    await tapRow(t, 'Open source licences');
    expect(find.byType(LicensePage), findsOneWidget);
    await env.done(t);
  });
}
