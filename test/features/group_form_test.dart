import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/features/split/ui/group_form_screen.dart';

import 'lenden_flow_test.dart' show openApp, settle;

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

Finder inForm(Finder f) => find.descendant(of: find.byType(GroupFormScreen), matching: f);

Future<void> seedGang(AppDatabase db) async {
  const ts = 1765800000000;
  for (final (id, name) in <(String, String)>[('r', 'Rahul'), ('p', 'Priya'), ('n', 'Neha'), ('a', 'Amit')]) {
    await db.into(db.persons).insert(PersonsCompanion.insert(id: id, name: name, createdAt: ts, updatedAt: ts));
  }
  await db.into(db.groups).insert(GroupsCompanion.insert(
      id: 'g', name: 'College gang', iconKind: 'emoji', iconValue: '🎓', createdAt: ts, updatedAt: ts));
  for (final pid in <String>['r', 'p', 'n', 'a']) {
    await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(groupId: 'g', personId: pid));
  }
}

/// Scrolls the form until [f] is built and on screen.
Future<void> reveal(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 150, scrollable: inForm(find.byType(Scrollable)).first);
  await t.pumpAndSettle();
}

/// Back to the top of the form, where the total is.
Future<void> top(WidgetTester t) async {
  await t.drag(inForm(find.byType(Scrollable)).first, const Offset(0, 3000));
  await t.pumpAndSettle();
}

Future<void> openSplit(WidgetTester t) async {
  await t.tap(find.bySemanticsLabel('Add'));
  await t.pumpAndSettle();
  await t.tap(find.bySemanticsLabel('Split a bill'));
  await settle(t);
}

void main() {
  testWidgets('PRD example: group, Amit out, ₹800, Neha ₹350, then saved', (t) async {
    phone(t);
    final env = await openApp(t, seed: seedGang);
    await openSplit(t);
    expect(find.text('Split a bill'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Group: none'));
    await settle(t);
    await t.tap(find.text('College gang'));
    await settle(t);
    await t.enterText(inForm(find.byType(TextField)).first, '800');
    await t.pump();
    await reveal(t, find.bySemanticsLabel("Rahul's share ₹160, change"));

    await reveal(t, find.bySemanticsLabel('Amit in this bill'));
    await t.tap(find.bySemanticsLabel('Amit in this bill'));
    await t.pump();
    expect(find.text('Not in this bill'), findsOneWidget);
    expect(find.bySemanticsLabel("Rahul's share ₹200, change"), findsOneWidget);

    await reveal(t, find.bySemanticsLabel("Neha's share ₹200, change"));
    await t.tap(find.bySemanticsLabel("Neha's share ₹200, change"));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '350');
    await t.tap(find.text('Set'));
    await t.pumpAndSettle();
    expect(find.text("Save bill · You'll get ₹750"), findsOneWidget);
    await reveal(t, find.text('Edited · tap lock to reset'));
    await reveal(t, find.text("You'll get from 3 friends"));
    await top(t);
    expect(find.text('950'), findsOneWidget, reason: 'only the total changed');
    await t.enterText(inForm(find.byType(TextField)).at(1), 'Dinner');
    await t.pump();
    await t.tap(find.text("Save bill · You'll get ₹750"));
    await settle(t);

    expect(find.text("Overall, you'll get"), findsOneWidget);
    expect(_tile('You gave Neha'), findsOneWidget);
    expect(find.text('Bill'), findsNWidgets(3));
    final bill = await t.runAsync(() => env.db.select(env.db.bills).getSingle());
    expect(bill!.userSharePaise, 20000);
    expect(bill.groupId, 'g');
    await env.done(t);
  });

  testWidgets('checks before saving; total below edited shares is refused', (t) async {
    phone(t);
    final env = await openApp(t, seed: seedGang);
    await openSplit(t);
    await t.enterText(inForm(find.byType(TextField)).first, '500');
    await t.tap(find.text('Save bill'));
    await t.pump();
    expect(find.text('Tick at least one friend.'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Group: none'));
    await settle(t);
    await t.tap(find.text('College gang'));
    await settle(t);
    await reveal(t, find.bySemanticsLabel("Rahul's share ₹100, change"));
    await t.tap(find.bySemanticsLabel("Rahul's share ₹100, change"));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '400');
    await t.tap(find.text('Set'));
    await t.pumpAndSettle();
    await top(t);
    await t.enterText(inForm(find.byType(TextField)).first, '300');
    await t.pump();
    expect(find.text("The total can't be less than the edited shares (₹400)."), findsOneWidget);

    await reveal(t, find.byTooltip("Reset Rahul's share"));
    await t.tap(find.byTooltip("Reset Rahul's share"));
    await t.pump();
    expect(find.text('Edited · tap lock to reset'), findsNothing);
    await env.done(t);
  });

  testWidgets('Edit on a bill share opens the whole bill; unticking removes that share', (t) async {
    phone(t);
    final env = await openApp(t, seed: seedGang);
    await openSplit(t);
    await t.tap(find.bySemanticsLabel('Group: none'));
    await settle(t);
    await t.tap(find.text('College gang'));
    await settle(t);
    await t.enterText(inForm(find.byType(TextField)).first, '1000');
    await t.pump();
    await t.tap(find.text("Save bill · You'll get ₹800"));
    await settle(t);

    await t.drag(_tile('You gave Priya'), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Edit'));
    await settle(t);
    expect(find.text('Edit bill'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    await reveal(t, find.bySemanticsLabel('Priya in this bill'));
    await t.tap(find.bySemanticsLabel('Priya in this bill'));
    await t.pump();
    await t.tap(find.text("Save bill · You'll get ₹750"));
    await settle(t);
    expect(_tile('You gave Priya'), findsNothing);
    expect(_tile('You gave Rahul'), findsOneWidget);
    await env.done(t);
  });
}

/// An entry tile by what a screen reader hears ("You gave Rahul, ..."): the
/// tile itself shows only the name.
Finder _tile(String headline) => find.bySemanticsLabel(RegExp('^${RegExp.escape(headline)},'));
