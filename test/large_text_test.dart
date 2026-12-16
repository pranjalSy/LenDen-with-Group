import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:lenden/features/split/data/bills_repository.dart';
import 'package:lenden/features/split/logic/split_engine.dart';

import 'features/group_form_test.dart' show phone, seedGang;
import 'features/lenden_flow_test.dart' show openApp, settle;
import 'helpers.dart';

/// Accessibility (build plan Phase 7): every main screen at a phone size
/// with large text. Any overflow fails the test and says where.
Future<void> seed(AppDatabase db) async {
  await seedGang(db);
  await db.update(db.persons).replace(
        const PersonRow(id: 'r', name: 'Rahul Sharma Kumar Verma', phone: '+91 98765 43210', createdAt: 0, updatedAt: 0),
      );
  final people = LendenRepository(db, clock: () => DateTime(2026, 12, 15, 9));
  final bills = BillsRepository(db, people, clock: () => DateTime(2026, 12, 15, 9));
  await bills.saveBill(BillDraft(
    split: SplitState.start(total: const Money(12345678), friendIds: const <String>[]).chooseGroup(<String>['r', 'p', 'n']),
    date: DateTime(2026, 12, 14),
    title: 'A very long dinner bill title for testing',
    groupId: 'g',
  ));
  await people.addEntry(EntryDraft(
    type: EntryType.took,
    amount: const Money(987654321),
    date: DateTime(2026, 12, 15),
    personId: 'p',
    title: 'Rent for the flat in the city centre',
  ));
}

/// Scrolls the current screen until [f] is on screen, then taps it.
Future<void> reach(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
  await Scrollable.ensureVisible(t.element(f), alignment: 0.4);
  await t.pumpAndSettle();
  await t.tap(f);
  await settle(t);
}

Future<void> visit(WidgetTester t) async {
  Future<void> tab(String name) async {
    await t.tap(find.bySemanticsLabel(name).last);
    await settle(t);
  }

  Future<void> back() async {
    // The back button sits at the top of a scrolled list.
    await t.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.arrow_back_rounded).last);
    await settle(t);
  }

  // Home, then a friend's ledger and the group, from the tiles.
  await reach(t, find.bySemanticsLabel(RegExp(r'^You took from Priya')));
  expect(find.text('You owe Priya'), findsOneWidget);
  await back();
  await reach(t, find.bySemanticsLabel(RegExp(r'^You gave Rahul')));
  expect(find.text('College gang'), findsOneWidget);
  await reach(t, find.textContaining('A very long dinner'));
  expect(find.text('You paid'), findsOneWidget);
  await back();
  await back();

  await tab('Contacts');
  await tab('Groups');
  await tab('Settings');
  await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
  await settle(t);
  await tab('Home');

  // The forms.
  await t.tap(find.bySemanticsLabel('Add'));
  await settle(t);
  await t.tap(find.bySemanticsLabel('You gave'));
  await settle(t);
  await t.tap(find.byIcon(Icons.close_rounded).last);
  await settle(t);
  await t.tap(find.bySemanticsLabel('Add'));
  await settle(t);
  await t.tap(find.bySemanticsLabel('Split a bill'));
  await settle(t);
  await t.tap(find.byIcon(Icons.close_rounded).last);
  await settle(t);
}

void main() {
  for (final scale in <double>[1.5, 2.0]) {
    testWidgets('main screens fit with text at ${scale}x', (t) async {
      phone(t);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final env = await openApp(t, seed: seed);
      await visit(t);
      await env.done(t);
    });
  }

  testWidgets('lock and onboarding fit with text at 2x', (t) async {
    phone(t);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    var env = TestEnv(settings: onboarded);
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    expect(find.text('Forgot PIN?'), findsOneWidget);
    await env.done(t);

    env = TestEnv();
    await t.pumpWidget(env.app());
    await t.pumpAndSettle();
    await t.tap(find.text('Get started'));
    await settle(t);
    await env.done(t);
  });
}
