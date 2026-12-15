import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/contacts/data/phone_contacts.dart';
import 'package:lenden/features/contacts/logic/contacts_providers.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:lenden/features/lenden/ui/lenden_form_screen.dart';

import 'lenden_flow_test.dart' show openApp, settle;

Friend friend(String id, String name, {String? phone, int paise = 0}) => Friend(
      id: id,
      name: name,
      phone: phone,
      phoneKey: phone == null ? null : LendenRepository.phoneKey(phone),
      balance: Money(paise),
    );

void main() {
  group('mergeContacts', () {
    test('a contact with a friend\'s number shows as that friend; the rest stay contacts', () {
      final rows = mergeContacts(
        <Friend>[friend('r', 'Rahul', phone: '9876543210', paise: 50000), friend('n', 'Neha')],
        const <PhoneContact>[
          PhoneContact(id: '1', name: 'Rahul Sharma', phones: <String>['+91 98765 43210']),
          PhoneContact(id: '2', name: 'aditi Rao', phones: <String>['99300 18265']),
        ],
      );
      expect(rows.map((r) => r.name), <String>['aditi Rao', 'Neha', 'Rahul']);
      expect(rows[2].friend!.id, 'r');
      expect(rows[0].friend, isNull);
      expect(rows[1].contact, isNull, reason: 'a friend added by name has no contact');
    });

    test('search matches names and numbers, ignoring spaces', () {
      expect(matchesSearch('rah', 'Rahul', null), isTrue);
      expect(matchesSearch('98765 4', 'X', '+91 98765 43210'), isTrue);
      expect(matchesSearch('555', 'X', '+91 98765 43210'), isFalse);
      expect(matchesSearch('98zz', 'X', '+91 98765 43210'), isFalse, reason: 'letters mean a name search');
    });
  });

  testWidgets('the card asks for contacts; Not now hides it', (t) async {
    final env = await openApp(t);
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    expect(find.text('See your phone contacts here'), findsOneWidget);
    await t.tap(find.text('Not now'));
    await settle(t);
    expect(find.text('See your phone contacts here'), findsNothing);
    await env.done(t);
  });

  testWidgets('blocked access opens app settings instead', (t) async {
    final env = await openApp(t, before: (e) => e.contacts.access = ContactsAccess.blocked);
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    await t.tap(find.text('Open settings'));
    await settle(t);
    expect(env.contacts.settingsOpened, 1);
    await env.done(t);
  });

  testWidgets('allow, pick a contact with two numbers, save: they become a friend', (t) async {
    final env = await openApp(t, before: (e) {
      e.contacts.contacts = const <PhoneContact>[
        PhoneContact(id: '1', name: 'Kavya Nair', phones: <String>['+91 99876 21450', '022 2345 6789']),
        PhoneContact(id: '2', name: 'Deepak Joshi', phones: <String>['98922 60913']),
      ];
    });
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    await t.tap(find.text('Allow contacts'));
    await settle(t);
    expect(find.text('All contacts'), findsOneWidget);
    expect(find.text('Deepak Joshi'), findsOneWidget);

    // Search by number.
    await t.enterText(find.byType(TextField).first, '99876');
    await settle(t);
    expect(find.text('Deepak Joshi'), findsNothing);
    await t.tap(find.text('Kavya Nair'));
    await settle(t);
    expect(find.text('Which number for Kavya Nair?'), findsOneWidget);
    await t.tap(find.text('+91 99876 21450').last);
    await settle(t);
    expect(find.text('Lent money'), findsOneWidget);
    expect(find.text('Kavya Nair'), findsOneWidget);
    await t.enterText(
        find.descendant(of: find.byType(LendenFormScreen), matching: find.byType(TextField)).first, '400');
    await t.pump();
    await t.tap(find.text('Save · Kavya owes you ₹400'));
    await settle(t);

    final person = (await t.runAsync(() => env.db.select(env.db.persons).getSingle()))!;
    expect(person.name, 'Kavya Nair');
    expect(person.phoneKey, '9987621450');
    expect(find.text("You'll get"), findsOneWidget, reason: 'the contact row now shows the balance');
    await env.done(t);
  });

  testWidgets("a friend's number opens their ledger; a taken name asks for a new one", (t) async {
    const ts = 1765800000000;
    final env = await openApp(t, before: (e) {
      e.contacts.access = ContactsAccess.granted;
      e.contacts.contacts = const <PhoneContact>[
        PhoneContact(id: '1', name: 'Rahul Office', phones: <String>['+91 98765 43210']),
        PhoneContact(id: '2', name: 'Rahul', phones: <String>['91111 22222']),
      ];
    }, seed: (db) async {
      await db.into(db.persons).insert(PersonsCompanion.insert(
          id: 'r', name: 'Rahul', phone: const Value('98765 43210'), phoneKey: const Value('9876543210'),
          createdAt: ts, updatedAt: ts));
    });
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    // "Rahul Office" has Rahul's number, so it is Rahul.
    expect(find.text('Rahul Office'), findsNothing);

    // The other "Rahul" contact has a new number but a taken name.
    await t.tap(find.bySemanticsLabel('Rahul, 91111 22222, add an entry'));
    await settle(t);
    expect(find.text('Change the name'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Rahul Gym');
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.text('Lent money'), findsOneWidget);
    expect(find.text('Rahul Gym'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await settle(t);

    await t.tap(find.bySemanticsLabel('Rahul, 98765 43210, Settled'));
    await settle(t);
    expect(find.text('All settled with Rahul'), findsOneWidget);
    await env.done(t);
  });
}
