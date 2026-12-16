import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';

import '../helpers.dart';
import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show openApp, settle;

const int ts = 1765800000000;

Future<void> seed(AppDatabase db) async {
  await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: ts, updatedAt: ts));
  for (final (id, paise) in <(String, int)>[('e1', 50000), ('e2', 20000)]) {
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: id, personId: 'r', type: 'gave', amountPaise: paise, date: '2026-12-10', createdAt: ts, updatedAt: ts));
  }
}

Future<void> openData(WidgetTester t, String row) async {
  await t.tap(find.bySemanticsLabel('Settings'));
  await settle(t);
  final f = find.bySemanticsLabel(RegExp('^$row'));
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pumpAndSettle();
  await t.tap(f);
  await settle(t);
}

void main() {
  testWidgets('Export CSV warns, then shares a dated backup file', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    await openData(t, 'Export CSV');
    expect(find.text('Export a backup'), findsOneWidget);
    await t.tap(find.text('Export'));
    await settle(t);
    final (name, text) = env.files.shared.single;
    expect(name, 'lenden-backup-2026-12-15.csv');
    expect(text.startsWith('\uFEFFrecord_type'), isTrue);
    expect(text, contains('entry,e1,'));
    env.files.toPick = text;
    await env.done(t);
  });

  testWidgets('Import CSV (Merge) brings back a deleted entry and skips the rest', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    await openData(t, 'Export CSV');
    await t.tap(find.text('Export'));
    await settle(t);
    env.files.toPick = env.files.shared.single.$2;
    await t.runAsync(() => (env.db.delete(env.db.entries)..where((e) => e.id.equals('e2'))).go());

    await t.tap(find.bySemanticsLabel(RegExp('^Import CSV')));
    await settle(t);
    expect(find.text('1 new entries'), findsOneWidget);
    expect(find.text('1 already here, skipped'), findsOneWidget);
    await t.tap(find.text('Import'));
    await settle(t);
    expect(find.text('Import done'), findsOneWidget);
    expect(find.textContaining('1 added'), findsOneWidget);
    await t.tap(find.text('OK'));
    await settle(t);
    final rows = await t.runAsync(() => env.db.select(env.db.entries).get());
    expect(rows!.map((e) => e.id).toSet(), <String>{'e1', 'e2'});
    await env.done(t);
  });

  testWidgets('a bad file shows its errors and changes nothing', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    env.files.toPick = 'record_type,person_name,type,amount,date\r\nentry,Rahul,lent,200,2026-12-01\r\n';
    await openData(t, 'Import CSV');
    expect(find.text("This file can't be imported"), findsOneWidget);
    expect(find.textContaining('Line 2:'), findsOneWidget);
    await t.tap(find.text('Close'));
    await settle(t);
    final rows = await t.runAsync(() => env.db.select(env.db.entries).get());
    expect(rows, hasLength(2));
    await env.done(t);
  });

  testWidgets('Replace all asks first, then swaps in the file', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    env.files.toPick = 'record_type,person_name,type,amount,date\r\nentry,Neha,took,75,2026-12-01\r\n';
    await openData(t, 'Import CSV');
    await t.tap(find.text('Replace all').first);
    await t.pumpAndSettle();
    expect(find.text('Everything in LenDen now is replaced by this file.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Replace all'));
    await settle(t);
    expect(find.text('Replace everything?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Replace all'));
    await settle(t);
    await t.tap(find.text('OK'));
    await settle(t);
    final people = await t.runAsync(() => env.db.select(env.db.persons).get());
    expect(people!.map((p) => p.name), <String>['Neha']);
    await env.done(t);
  });
}
