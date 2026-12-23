import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/features/contacts/data/phone_contacts.dart';

import '../helpers.dart';

/// Opens the app unlocked, as someone who finished onboarding.
Future<TestEnv> openApp(
  WidgetTester t, {
  Future<void> Function(AppDatabase db)? seed,
  void Function(TestEnv env)? before,
}) async {
  final env = TestEnv(settings: onboarded);
  before?.call(env);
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
  settleTests();
  deleteFriendTests();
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
    expect(_tile('You gave Rahul'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    // Tapping the tile opens Rahul's ledger.
    await t.tap(_tile('You gave Rahul'));
    await settle(t);
    expect(find.text('Rahul owes you'), findsOneWidget);
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(t);

    // Contacts: Recent and the A to Z list.
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    expect(find.text('Recent'), findsOneWidget);
    await t.tap(find.text('Not now'));
    await settle(t);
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
    expect(_tile('You gave Priya'), findsOneWidget);

    await t.drag(_tile('You gave Priya'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(_tile('You gave Priya'), findsNothing);
    expect(find.text("Deleted Priya's ₹300"), findsOneWidget);

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(_tile('You gave Priya'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await env.done(t);
  });

  testWidgets('a full swipe deletes at once; Edit opens the filled form', (t) async {
    final env = await openApp(t);
    await addLent(t, amount: '150', name: 'Amit');

    await t.drag(_tile('You gave Amit'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await settle(t);
    expect(find.text('Edit entry'), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '175');
    await t.tap(find.textContaining('Save ·'));
    await settle(t);
    expect(find.text('+₹175'), findsWidgets);

    await t.drag(_tile('You gave Amit'), const Offset(-500, 0));
    await settle(t);
    expect(_tile('You gave Amit'), findsNothing);
    await t.pump(const Duration(seconds: 6));
    await env.done(t);
  });
}

/// Seeds one friend and one entry, then opens their ledger from Contacts.
Future<TestEnv> openLedger(WidgetTester t, {required String type, required int paise}) async {
  const ts = 1765800000000;
  final env = await openApp(t, before: (e) => e.contacts.access = ContactsAccess.granted, seed: (db) async {
    await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul Sharma', createdAt: ts, updatedAt: ts));
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 'e1', personId: 'r', type: type, amountPaise: paise, date: '2026-12-10', createdAt: ts, updatedAt: ts));
  });
  await t.tap(find.bySemanticsLabel('Contacts'));
  await settle(t);
  await t.tap(find.text('Rahul Sharma'));
  await settle(t);
  return env;
}

void settleTests() {
  testWidgets('settle part, then the rest with Settle full; Undo takes it back', (t) async {
    final env = await openLedger(t, type: 'gave', paise: 120000);
    expect(find.text('Rahul owes you'), findsOneWidget);
    await t.tap(find.text('Settle up'));
    await t.pumpAndSettle();
    expect(find.text('Settle full ₹1,200'), findsOneWidget);
    expect(find.text("Type what Rahul paid back, if it's only part of it"), findsOneWidget);

    await t.enterText(find.byType(TextField).last, '1300');
    await t.pump();
    expect(find.text("That's more than Rahul owes (₹1,200)."), findsOneWidget);

    await t.enterText(find.byType(TextField).last, '500');
    await t.pump();
    expect(find.text('Received from Rahul'), findsOneWidget);
    expect(find.text('Rahul will still owe '), findsOneWidget);
    await t.tap(find.text('Settle ₹500'));
    await settle(t);
    expect(find.text('Settled ₹500 with Rahul'), findsOneWidget);
    expect(_tile('Rahul paid you back'), findsOneWidget);
    expect(find.bySemanticsLabel('₹700'), findsWidgets);

    await t.tap(find.text('Undo'));
    await settle(t);
    expect(find.text('Settlement undone'), findsOneWidget);
    expect(_tile('Rahul paid you back'), findsNothing);

    await t.tap(find.text('Settle up'));
    await t.pumpAndSettle();
    await t.tap(find.text('Settle full ₹1,200'));
    await settle(t);
    expect(find.text('All settled with Rahul'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await env.done(t);
  });

  testWidgets('when you owe, the sheet says Paid back', (t) async {
    final env = await openLedger(t, type: 'took', paise: 35000);
    expect(find.text('You owe Rahul'), findsOneWidget);
    await t.tap(find.text('Settle up'));
    await t.pumpAndSettle();
    expect(find.text('Paid back ₹350 in full'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '200');
    await t.pump();
    expect(find.text("You'll still owe "), findsOneWidget);
    await t.tap(find.text('Paid back ₹200'));
    await settle(t);
    expect(find.text('Paid ₹200 to Rahul'), findsOneWidget);
    expect(_tile('You paid Rahul back'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await env.done(t);
  });

  testWidgets('Edit on a settlement opens Settle up with its amount', (t) async {
    final env = await openLedger(t, type: 'gave', paise: 120000);
    await t.tap(find.text('Settle up'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '500');
    await t.pump();
    await t.tap(find.text('Settle ₹500'));
    await settle(t);
    await t.pump(const Duration(seconds: 6));

    await t.drag(_tile('Rahul paid you back'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('Edit settlement'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '1200');
    await t.pump();
    await t.tap(find.text('Save ₹1,200'));
    await settle(t);
    expect(find.text('All settled with Rahul'), findsOneWidget);
    await env.done(t);
  });
}

void deleteFriendTests() {
  testWidgets('deleting a friend who still owes warns first, then removes them', (t) async {
    final env = await openLedger(t, type: 'gave', paise: 120000);
    await t.tap(find.bySemanticsLabel('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete Rahul'));
    await settle(t);
    expect(find.text('Delete Rahul Sharma?'), findsOneWidget);
    expect(
      find.text("Rahul still owes you ₹1,200. Their 1 entry will be deleted too. This can't be undone."),
      findsOneWidget,
    );

    await t.tap(find.text('Cancel'));
    await settle(t);
    expect(find.text('Rahul owes you'), findsOneWidget, reason: 'Cancel keeps everything');

    await t.tap(find.bySemanticsLabel('More'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete Rahul'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Deleted Rahul Sharma'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Rahul Sharma')), findsNothing);
    final left = await t.runAsync(() => env.db.select(env.db.entries).get());
    expect(left, isEmpty);
    await t.pump(const Duration(seconds: 5));
    await env.done(t);
  });
}

/// An entry tile by what a screen reader hears ("You gave Rahul, ..."): the
/// tile itself shows only the name.
Finder _tile(String headline) => find.bySemanticsLabel(RegExp('^${RegExp.escape(headline)},'));
