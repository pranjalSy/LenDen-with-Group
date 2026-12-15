import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/features/contacts/data/phone_contacts.dart';
import 'package:lenden/features/groups/ui/group_edit_screen.dart';

import 'lenden_flow_test.dart' show openApp, settle;

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

Finder inEditor(Finder f) => find.descendant(of: find.byType(GroupEditScreen), matching: f);

void main() {
  testWidgets('make a group: checks, an icon, people by name, then it shows on the tab', (t) async {
    phone(t);
    const ts = 1765800000000;
    final env = await openApp(t, before: (e) => e.contacts.access = ContactsAccess.denied, seed: (db) async {
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul Sharma', createdAt: ts, updatedAt: ts));
    });
    await t.tap(find.bySemanticsLabel('Groups'));
    await settle(t);
    expect(find.text('No groups yet'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('New group').first);
    await settle(t);
    expect(find.text('New group'), findsOneWidget);

    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Give the group a name.'), findsOneWidget);
    expect(find.text('Add at least one friend.'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Emoji 🏠'));
    await t.enterText(inEditor(find.byType(TextField)), 'Flatmates');
    await t.tap(find.text('Add people'));
    await settle(t);
    await t.tap(find.text('Rahul Sharma'));
    await settle(t);
    await t.tap(find.text('Add people'));
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Neha');
    await t.pumpAndSettle();
    await t.tap(find.text('Add "Neha"'));
    await settle(t);
    expect(find.text('3'), findsOneWidget, reason: 'two friends and you');

    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Flatmates'), findsOneWidget);
    expect(find.text('3 people · no bills yet'), findsOneWidget);
    expect(find.text('🏠'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('edit a group: remove someone, switch to an icon, then delete it', (t) async {
    phone(t);
    const ts = 1765800000000;
    final env = await openApp(t, seed: (db) async {
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: ts, updatedAt: ts));
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'p', name: 'Priya', createdAt: ts, updatedAt: ts));
      await db.into(db.groups).insert(GroupsCompanion.insert(
          id: 'g', name: 'Goa trip', iconKind: 'emoji', iconValue: '🏖️', createdAt: ts, updatedAt: ts));
      await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(groupId: 'g', personId: 'r'));
      await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(groupId: 'g', personId: 'p'));
    });
    await t.tap(find.bySemanticsLabel('Groups'));
    await settle(t);
    await t.tap(find.text('Goa trip'));
    await settle(t);
    expect(find.text('All settled in this group'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Edit group'));
    await settle(t);
    expect(find.text('Edit group'), findsOneWidget);
    await t.tap(find.byTooltip('Remove Priya'));
    await t.tap(find.text('Icons'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Icon flight'));
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('2 people · 0 bills'), findsOneWidget, reason: 'back on the group detail');

    await t.tap(find.bySemanticsLabel('Edit group'));
    await settle(t);
    await t.ensureVisible(find.text('Delete group'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete group'));
    await settle(t);
    expect(find.text("Its bills stay in each friend's ledger."), findsOneWidget);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('No groups yet'), findsOneWidget);
    await env.done(t);
  });
}
