import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/period.dart';

import 'lenden_flow_test.dart' show openApp, settle;

void main() {
  final now = DateTime(2026, 12, 15, 10);

  group('Period', () {
    test('labels', () {
      expect(Period.month(now).label(), 'December 2026');
      expect(Period.months(DateTime(2026, 10), 3).label(), 'Oct – Dec 2026');
      expect(Period.months(DateTime(2025, 11), 3).label(), 'Nov 2025 – Jan 2026');
      expect(Period.months(DateTime(2026), 12).label(), '2026');
      expect(Period.days(DateTime(2026, 12, 14), DateTime(2026, 12, 5)).label(), '5 Dec – 14 Dec 2026');
      expect(Period.days(DateTime(2026, 12, 5), DateTime(2026, 12, 14)).days, 10);
    });

    test('shift keeps the size; next stops at today', () {
      final q = Period.months(DateTime(2026, 10), 3);
      expect(q.shift(-1).from, DateTime(2026, 7));
      expect(q.shift(-1).to, DateTime(2026, 9, 30));
      expect(q.canNext(now), isFalse);
      expect(Period.month(DateTime(2026, 11)).canNext(now), isTrue);
      final d = Period.days(DateTime(2026, 12, 1), DateTime(2026, 12, 5));
      expect(d.shift(1).from, DateTime(2026, 12, 6));
      expect(d.shift(1).canNext(now), isTrue, reason: '11 Dec to 15 Dec is still not the future');
      expect(d.shift(2).canNext(now), isFalse, reason: 'after 11–15 Dec comes the future');
    });

    test('summary words', () {
      expect(Period.month(now).summaryLabel(now), 'This month');
      expect(Period.month(DateTime(2026, 11)).summaryLabel(now), 'November');
      expect(Period.months(DateTime(2026), 12).summaryLabel(now), 'This period');
    });
  });

  /// A phone-sized screen (360 x 800), so the sheet has to fit like on a phone.
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  Future<void> seed(AppDatabase db) async {
    const ts = 1765800000000;
    await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: ts, updatedAt: ts));
    for (final (id, date, paise) in <(String, String, int)>[
      ('a', '2026-12-10', 10000),
      ('b', '2026-11-20', 20000),
      ('c', '2026-10-05', 30000),
      ('d', '2026-06-01', 40000),
    ]) {
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: id, personId: 'r', type: 'gave', amountPaise: paise, date: date, createdAt: ts, updatedAt: ts));
    }
  }

  testWidgets('Last 3 months from the calendar shows Oct to Dec', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    expect(find.text('+₹100'), findsWidgets);
    expect(find.text('+₹300'), findsNothing);
    await t.tap(find.bySemanticsLabel('December 2026, change period'));
    await t.pumpAndSettle();
    await t.tap(find.text('Last 3 months'));
    await settle(t);
    expect(find.text('Oct – Dec 2026'), findsOneWidget);
    expect(find.text('This period'), findsOneWidget);
    expect(find.text('+₹300'), findsWidgets);
    expect(find.text('+₹400'), findsNothing);
    await t.tap(find.bySemanticsLabel('Previous period'));
    await settle(t);
    expect(find.text('Jul – Sep 2026'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('Month mode marks months with entries and shows the picked one', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    await t.tap(find.bySemanticsLabel('December 2026, change period'));
    await t.pumpAndSettle();
    await settle(t);
    expect(find.bySemanticsLabel('June 2026, has entries'), findsOneWidget);
    expect(find.bySemanticsLabel('July 2026'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('June 2026, has entries'));
    await t.pumpAndSettle();
    await t.tap(find.text('Show June 2026'));
    await settle(t);
    expect(find.text('June'), findsOneWidget);
    expect(find.text('+₹400'), findsWidgets);
    await env.done(t);
  });

  testWidgets('Custom range: first day, last day, then Show', (t) async {
    phone(t);
    final env = await openApp(t, seed: seed);
    await t.tap(find.bySemanticsLabel('December 2026, change period'));
    await t.pumpAndSettle();
    await t.tap(find.text('Custom range'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Wednesday, 16 December 2026'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Previous month'));
    await t.pumpAndSettle();
    await settle(t);
    await t.tap(find.bySemanticsLabel('Friday, 20 November 2026, has entries'));
    await t.pump();
    await t.tap(find.bySemanticsLabel('Wednesday, 18 November 2026'));
    await t.pumpAndSettle();
    await t.tap(find.text('Show 18 Nov – 20 Nov 2026 · 3 days'));
    await settle(t);
    expect(find.text('18 Nov – 20 Nov 2026'), findsOneWidget);
    expect(find.text('+₹200'), findsWidgets);
    await env.done(t);
  });
}
