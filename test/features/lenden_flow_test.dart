import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/security/security_providers.dart';

import '../helpers.dart';

/// Opens the app unlocked, as someone who finished onboarding.
Future<TestEnv> openApp(WidgetTester t, {Future<void> Function(AppDatabase db)? seed}) async {
  final env = TestEnv(settings: onboarded);
  if (seed != null) await t.runAsync(() => seed(env.db));
  await t.pumpWidget(env.app());
  await t.pumpAndSettle();
  env.container(t).read(lockProvider.notifier).unlock();
  await t.pumpAndSettle();
  return env;
}

Future<void> settle(WidgetTester t) async {
  await t.pumpAndSettle();
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
  await t.pumpAndSettle();
}

/// Lent money with a brand-new friend, from the + menu.
Future<void> addLent(WidgetTester t, {required String amount, required String name, String? title}) async {
  await t.tap(find.bySemanticsLabel('Add'));
  await t.pumpAndSettle();
  await t.tap(find.bySemanticsLabel('You gave'));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).first, amount);
  if (title != null) await t.enterText(find.byType(TextField).at(1), title);
  await t.tap(find.bySemanticsLabel('Lent to: pick a friend'));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField).last, name);
  await t.pumpAndSettle();
  await t.tap(find.text('Add "$name"'));
  await t.pumpAndSettle();
  await t.tap(find.textContaining('Save ·'));
  await settle(t);
}

void main() {
  testWidgets('the form checks amount and friend before saving', (t) async {
    final env = await openApp(t);
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('You took'));
    await t.pumpAndSettle();
    expect(find.text('Borrowed money'), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Enter an amount.'), findsOneWidget);
    expect(find.text('Pick who this is with.'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '10.555');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Use at most 2 digits after the point.'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('lent money to a new friend shows on Home, Contacts and the ledger', (t) async {
    final env = await openApp(t);
    await addLent(t, amount: '500', name: 'Rahul Sharma', title: 'Dinner');

    // Home: totals and the tile under Today.
    expect(find.text("Overall, you'll get"), findsOneWidget);
    expect(find.text('You gave Rahul Sharma'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    // Tapping the tile opens Rahul's ledger.
    await t.tap(find.text('You gave Rahul Sharma'));
    await settle(t);
    expect(find.text('Rahul owes you'), findsOneWidget);
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(t);

    // Contacts: Recent and the A to Z list.
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text("You'll get"), findsOneWidget);
    await env.done(t);
  });

  testWidgets('the same entry twice within 10 seconds asks first', (t) async {
    final env = await openApp(t);
    await addLent(t, amount: '200', name: 'Neha');
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('You gave'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '200');
    await t.tap(find.bySemanticsLabel('Lent to: pick a friend'));
    await t.pumpAndSettle();
    await t.tap(find.text('Neha').last);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Save ·'));
    await settle(t);
    expect(find.text('This entry was just added'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(find.text('Lent money'), findsOneWidget, reason: 'still on the form');
    await env.done(t);
  });

  testWidgets('swipe Delete removes the entry and Undo brings it back', (t) async {
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    expect(find.text('You gave Priya'), findsOneWidget);

    await t.drag(find.text('You gave Priya'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('You gave Priya'), findsNothing);
    expect(find.text("Deleted Priya's ₹300"), findsOneWidget);

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(find.text('You gave Priya'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await env.done(t);
  });

  testWidgets('a full swipe deletes at once; Edit opens the filled form', (t) async {
    final env = await openApp(t);
    await addLent(t, amount: '150', name: 'Amit');

    await t.drag(find.text('You gave Amit'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await settle(t);
    expect(find.text('Edit entry'), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '175');
    await t.tap(find.textContaining('Save ·'));
    await settle(t);
    expect(find.text('+₹175'), findsWidgets);

    await t.drag(find.text('You gave Amit'), const Offset(-500, 0));
    await settle(t);
    expect(find.text('You gave Amit'), findsNothing);
    await t.pump(const Duration(seconds: 6));
    await env.done(t);
  });
}
