import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/core/money/money_format.dart';
import 'package:lenden/features/import_export/data/pdf_report.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:pdf/widgets.dart' as pw;

import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show openApp, settle;

pw.Font font(String f) => pw.Font.ttf(ByteData.sublistView(File('assets/fonts/pdf/$f').readAsBytesSync()));

void main() {
  test('file names', () {
    expect(PdfReport.fileName(DateTime(2026, 12, 6)), 'lenden-report-2026-12-06.pdf');
    expect(PdfReport.fileName(DateTime(2026, 12, 6), friend: 'Rahul Sharma'), 'lenden-rahul-sharma-2026-12-06.pdf');
  });

  test('builds a PDF with the summary and every friend, ₹ included', () async {
    const ts = 1765800000000;
    EntryItem e(String id, String type, int paise, String date, {bool settle = false, String? title}) => EntryItem(
          personName: 'Rahul Sharma',
          row: EntryRow(
            id: id, personId: 'r', type: type, amountPaise: paise, date: date, title: title,
            isSettlement: settle, shareLocked: false, createdAt: ts, updatedAt: ts,
          ),
        );
    final friends = <ReportFriend>[
      ReportFriend(
        friend: const Friend(id: 'r', name: 'Rahul Sharma', phone: '+91 98765 43210', balance: Money(70000)),
        entries: <EntryItem>[
          e('1', 'took', 50000, '2026-12-14', settle: true),
          for (var i = 0; i < 60; i++) e('g$i', 'gave', 2000, '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')}', title: 'Tea'),
        ],
      ),
      const ReportFriend(friend: Friend(id: 'p', name: 'Priya', balance: Money(-35000)), entries: <EntryItem>[]),
    ];
    final bytes = await PdfReport(regular: font('Roboto-Regular.ttf'), bold: font('Roboto-Bold.ttf')).build(
      userName: 'Pranjal',
      now: DateTime(2026, 12, 16, 9),
      fmt: MoneyFormatter(),
      friends: friends,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
  });

  test('a statement runs oldest first, with the balance after every entry', () {
    EntryItem e(String type, int paise, String date) => EntryItem(
      personName: 'Rahul',
      row: EntryRow(
        id: date, personId: 'r', type: type, amountPaise: paise, date: date,
        isSettlement: false, shareLocked: false, createdAt: 1, updatedAt: 1,
      ),
    );
    final lines = PdfReport.statement(<EntryItem>[
      e('took', 95000, '2026-12-15'),
      e('took', 20000, '2026-12-08'),
      e('gave', 50000, '2026-12-02'),
    ]);
    expect(lines.map((l) => l.entry.row.date), <String>['2026-12-02', '2026-12-08', '2026-12-15']);
    expect(lines.map((l) => l.balance), const <Money>[Money(50000), Money(30000), Money(-65000)]);
    expect(PdfReport.statement(const <EntryItem>[]), isEmpty);
  });

  test('emoji are left out, other text stays', () {
    expect(PdfReport.plain('Priya⚡ Room'), 'Priya Room');
    expect(PdfReport.plain('👨‍👩‍👧 Family 🏖️ 2026'), 'Family 2026');
    expect(PdfReport.plain('🎉'), '');
    expect(PdfReport.plain('Tea #1 · ₹50 (bill)'), 'Tea #1 · ₹50 (bill)');
  });

  testWidgets('Settings › Export PDF report › All friends shares a PDF', (t) async {
    phone(t);
    const ts = 1765800000000;
    final env = await openApp(t, seed: (db) async {
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: ts, updatedAt: ts));
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: 'e', personId: 'r', type: 'gave', amountPaise: 50000, date: '2026-12-10', createdAt: ts, updatedAt: ts));
    });
    await t.tap(find.bySemanticsLabel('Settings'));
    await settle(t);
    final row = find.bySemanticsLabel(RegExp('^Export PDF report'));
    await t.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(row);
    await settle(t);
    await t.tap(find.text('All friends'));
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await settle(t);
    final (name, bytes) = env.files.sharedBytes.single;
    expect(name, 'lenden-report-2026-12-15.pdf');
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    await env.done(t);
  });
}
