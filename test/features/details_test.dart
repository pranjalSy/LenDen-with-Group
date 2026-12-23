import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:lenden/features/split/data/bills_repository.dart';
import 'package:lenden/features/split/logic/split_engine.dart';

import 'group_form_test.dart' show phone, seedGang;
import 'lenden_flow_test.dart' show openApp, settle;

/// The gang, a ₹800 "Dinner" between you, Rahul, Priya and Neha (₹200 each),
/// and Priya paying back ₹100 inside the group.
Future<void> seedBill(AppDatabase db) async {
  await seedGang(db);
  final people = LendenRepository(db, clock: () => DateTime(2026, 12, 15, 9));
  final bills = BillsRepository(db, people, clock: () => DateTime(2026, 12, 15, 9));
  final split = SplitState.start(total: Money.units(800), friendIds: const <String>[])
      .chooseGroup(<String>['r', 'p', 'n', 'a'])
      .setIncluded('a', false);
  await bills.saveBill(BillDraft(split: split, date: DateTime(2026, 12, 14), title: 'Dinner', groupId: 'g'));
  await people.settle('p', Money.units(100), groupId: 'g');
}

void main() {
  testWidgets('a Bill tile opens its group; the group opens the bill; Delete removes it', (t) async {
    phone(t);
    final env = await openApp(t, seed: seedBill);
    await t.tap(_tile('You gave Rahul'));
    await settle(t);

    expect(find.text('College gang'), findsOneWidget);
    expect(find.text("In this group, you'll get"), findsOneWidget);
    expect(find.bySemanticsLabel('₹500'), findsWidgets);
    expect(find.text('5 people · 1 bill'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Total spent.*₹800', dotAll: true)), findsWidgets);
    expect(find.text('Paid back'), findsOneWidget);

    await t.scrollUntilVisible(find.bySemanticsLabel(RegExp(r'^Dinner, 14 December')), 200,
        scrollable: find.byType(Scrollable).last);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel(RegExp(r'^Dinner, 14 December')));
    await settle(t);
    expect(find.text('You paid'), findsOneWidget);
    expect(find.text("You'll get ₹600 from 3 friends"), findsOneWidget);
    expect(find.bySemanticsLabel('Neha, Owes you, ₹200'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Delete bill'));
    await settle(t);
    expect(find.text('Delete Dinner?'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Deleted Dinner'), findsOneWidget);
    final bills = await t.runAsync(() => env.db.select(env.db.bills).get());
    expect(bills, isEmpty);
    await t.pump(const Duration(seconds: 5));
    await env.done(t);
  });

  testWidgets('Settle up on a group settles only inside that group', (t) async {
    phone(t);
    final env = await openApp(t, seed: seedBill);
    await t.tap(find.bySemanticsLabel('Groups'));
    await settle(t);
    await t.tap(find.text('College gang'));
    await settle(t);
    await t.tap(find.text('Settle up'));
    await settle(t);
    expect(find.text('Settle with'), findsOneWidget);
    await t.tap(find.text('Priya').last);
    await settle(t);
    expect(find.text('Settle full ₹100'), findsOneWidget, reason: 'Priya owes ₹100 more in this group');
    await t.tap(find.text('Settle full ₹100'));
    await settle(t);

    final rows = await t.runAsync(
      () => (env.db.select(env.db.entries)..where((e) => e.personId.equals('p') & e.isSettlement.equals(true))).get(),
    );
    expect(rows!.map((e) => (e.amountPaise, e.groupId)), <Object>[(10000, 'g'), (10000, 'g')]);
    expect(find.bySemanticsLabel(RegExp(r'^Priya, .*Settled$')), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await env.done(t);
  });
}

/// An entry tile by what a screen reader hears ("You gave Rahul, ..."): the
/// tile itself shows only the name.
Finder _tile(String headline) => find.bySemanticsLabel(RegExp('^${RegExp.escape(headline)},'));
