import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/core/settings/app_settings.dart';
import 'package:lenden/core/theme/app_theme.dart';
import 'package:lenden/shared/widgets/amount_text.dart';
import 'package:lenden/shared/widgets/glass.dart';
import 'package:lenden/shared/widgets/pin_pad.dart';
import 'package:lenden/shared/widgets/step_frame.dart';

import 'lenden_flow_test.dart' show openApp, settle;
import 'settings_test.dart' show tapRow;

Widget host(Widget child, {bool still = false, bool contrast = false, bool weakPhone = false}) => ProviderScope(
      overrides: [solidGlassProvider.overrideWithValue(weakPhone)],
      child: MaterialApp(
        theme: buildLdTheme(Brightness.light),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still, highContrast: contrast),
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      ),
    );

void main() {
  group('rolling total', () {
    Widget amount(int units) =>
        AmountText(Money.units(units), style: LdType.hero, smallSymbol: true, roll: true);

    // One text run means the digits keep the font's own spacing.
    final oneRun = find.text('₹802', findRichText: true);

    testWidgets('is one text run at rest, rolls on a change, then is one run again', (t) async {
      await t.pumpWidget(host(amount(802)));
      expect(oneRun, findsOneWidget);
      final width = t.getSize(oneRun).width;

      await t.pumpWidget(host(amount(808)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('₹808', findRichText: true), findsNothing, reason: 'digits are apart mid-roll');
      await t.pumpAndSettle();
      expect(find.text('₹808', findRichText: true), findsOneWidget);
      expect(t.getSize(find.text('₹808', findRichText: true)).width, closeTo(width, 0.01));
    });

    testWidgets('changes without rolling when animations are off', (t) async {
      await t.pumpWidget(host(amount(802), still: true));
      await t.pumpWidget(host(amount(808), still: true));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('₹802', findRichText: true), findsNothing);
      expect(find.text('₹808', findRichText: true), findsOneWidget);
    });

    testWidgets('waits while a page covers it, then rolls', (t) async {
      final units = ValueNotifier<int>(802);
      addTearDown(units.dispose);
      await t.pumpWidget(host(ValueListenableBuilder<int>(valueListenable: units, builder: (_, v, _) => amount(v))));
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('form')), fullscreenDialog: true));
      await t.pumpAndSettle();
      units.value = 808;
      await t.pumpAndSettle();
      expect(find.text('₹802', findRichText: true, skipOffstage: false), findsOneWidget);
      nav.pop();
      await t.pumpAndSettle();
      expect(find.text('₹808', findRichText: true), findsOneWidget);
    });
  });

  group('PIN pad', () {
    testWidgets('right PIN shows the tick before it opens', (t) async {
      var opened = 0;
      Widget pad({bool busy = false, bool done = false}) =>
          host(PinPad(onCompleted: (_) {}, busy: busy, done: done, onDone: () => opened++));
      await t.pumpWidget(pad());
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      await t.pumpWidget(pad(busy: true));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.pumpWidget(pad(done: true));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(opened, 0, reason: 'the tick is seen first');
      await t.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('opens straight away when animations are off', (t) async {
      var opened = 0;
      Widget pad(bool done) => host(PinPad(onCompleted: (_) {}, done: done, onDone: () => opened++), still: true);
      await t.pumpWidget(pad(false));
      await t.pumpWidget(pad(true));
      await t.pump();
      expect(opened, 1);
    });
  });

  for (final still in <bool>[false, true]) {
    testWidgets('Save button calls onDone once (animations ${still ? 'off' : 'on'})', (t) async {
      var closed = 0;
      Widget button(bool done) =>
          host(PrimaryButton(label: 'Save', onPressed: () {}, done: done, onDone: () => closed++), still: still);
      await t.pumpWidget(button(false));
      await t.pumpWidget(button(true));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(closed, 1, reason: 'twice would close the page behind the form too');
    });
  }

  testWidgets('+ menu grows out of the button and is gone again when closed', (t) async {
    final env = await openApp(t);
    final item = find.text('You gave');
    double opacity() => t.widget<FadeTransition>(find.ancestor(of: item, matching: find.byType(FadeTransition)).first).opacity.value;
    expect(item, findsNothing, reason: 'not built until it is needed');
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(opacity(), inExclusiveRange(0, 1));
    await t.pumpAndSettle();
    expect(opacity(), 1);
    await t.tap(find.bySemanticsLabel('Close menu'));
    await t.pumpAndSettle();
    expect(opacity(), 0);
    await env.done(t);
  });

  group('glass level', () {
    final blur = find.byType(BackdropFilter);
    const glass = GlassSurface(child: SizedBox(width: 80, height: 40));

    testWidgets('is frosted by default, solid under high contrast and on weak phones', (t) async {
      await t.pumpWidget(host(glass));
      expect(blur, findsOneWidget);
      await t.pumpWidget(host(glass, contrast: true));
      expect(blur, findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(host(glass, weakPhone: true));
      expect(blur, findsNothing);
    });

    testWidgets('Settings turns the nav bar solid and saves it', (t) async {
      final env = await openApp(t);
      expect(blur, findsOneWidget);
      await t.tap(find.bySemanticsLabel('Settings'));
      await settle(t);
      await tapRow(t, 'Glass level');
      await t.tap(find.text('Solid'));
      await settle(t);
      expect(blur, findsNothing);
      expect(find.bySemanticsLabel('Glass level, Solid'), findsOneWidget);
      final saved = await t.runAsync(() => SettingsRepository(env.db).load());
      expect(saved!.glassLevel, GlassLevel.solid);
      expect(env.container(t).read(lockProvider), isFalse);
      await env.done(t);
    });
  });
}
