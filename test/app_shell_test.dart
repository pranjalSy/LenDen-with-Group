import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/security/security_providers.dart';

import 'helpers.dart';

/// Pumps the app as someone who finished onboarding and is unlocked.
Future<TestEnv> openApp(WidgetTester t, {Future<void> Function(AppDatabase db)? seed}) async {
  final env = TestEnv(settings: onboarded);
  if (seed != null) await t.runAsync(() => seed(env.db));
  await t.pumpWidget(env.app());
  await t.pumpAndSettle();
  env.container(t).read(lockProvider.notifier).unlock();
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pumpAndSettle();
  return env;
}

void main() {
  testWidgets('Home shows live totals from the database', (t) async {
    const ts = 1765800000000;
    final env = await openApp(t, seed: (db) async {
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: ts, updatedAt: ts));
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'p', name: 'Priya', createdAt: ts, updatedAt: ts));
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: 'e1', personId: 'r', type: 'gave', amountPaise: 120000, date: '2026-12-15', createdAt: ts, updatedAt: ts));
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: 'e2', personId: 'p', type: 'took', amountPaise: 35000, date: '2026-12-09', createdAt: ts, updatedAt: ts));
    });

    expect(find.text("Overall, you'll get"), findsOneWidget);
    expect(find.bySemanticsLabel('₹850'), findsOneWidget);
    expect(find.text('from 1 friend'), findsOneWidget);
    expect(find.text('to 1 friend'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('switches tabs; number format changes across the app', (t) async {
    final env = await openApp(t);
    expect(find.textContaining('No entries in'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Settings'));
    await t.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('1,00,000'), findsOneWidget);
    await Scrollable.ensureVisible(t.element(find.text('Number format')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(find.text('Number format'));
    await t.pumpAndSettle();
    await t.tap(find.text('International  100,000'));
    await t.pumpAndSettle();
    expect(find.text('100,000'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Groups'));
    await t.pumpAndSettle();
    expect(find.text('No groups yet'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('+ opens the menu and You gave opens the form', (t) async {
    final env = await openApp(t);
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Close menu'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('You gave'));
    await t.pumpAndSettle();
    expect(find.text('Lent money'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Close'));
    await t.pumpAndSettle();
    expect(find.text('LenDen'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('screen readers can press tabs and menu items', (t) async {
    final handle = t.ensureSemantics();
    final env = await openApp(t);
    for (final label in <String>['Contacts', 'Groups', 'Settings']) {
      expect(t.getSemantics(find.bySemanticsLabel(label)), isSemantics(isButton: true, hasTapAction: true));
    }
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    expect(t.getSemantics(find.bySemanticsLabel('You gave')), isSemantics(isButton: true, hasTapAction: true));
    await env.done(t);
    handle.dispose();
  });

  testWidgets('screen readers can press PIN keys', (t) async {
    final handle = t.ensureSemantics();
    final env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    for (final label in <String>['1', '0', 'Delete']) {
      expect(t.getSemantics(find.bySemanticsLabel(label)), isSemantics(isButton: true, hasTapAction: true));
    }
    await env.done(t);
    handle.dispose();
  });

  testWidgets('dark theme uses OLED black', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final env = await openApp(t);
    final context = t.element(find.byType(Scaffold).last);
    expect(Theme.of(context).scaffoldBackgroundColor, const Color(0xFF000000));
    await env.done(t);
  });
}
