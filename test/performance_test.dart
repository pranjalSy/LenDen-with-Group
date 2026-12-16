import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';

/// TRD "Performance": with 10,000 entries, Home's and Contacts' balances in
/// under 300 ms. This PC is faster than a mid-range phone, so the test
/// asks for well under that; the phone is checked by hand.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('10,000 entries across 200 friends stay fast', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = LendenRepository(db);
    const ts = 1765800000000;
    await db.batch((b) {
      for (var p = 0; p < 200; p++) {
        b.insert(db.persons, PersonsCompanion.insert(id: 'p$p', name: 'Friend $p', createdAt: ts, updatedAt: ts));
      }
      for (var i = 0; i < 10000; i++) {
        final day = DateTime(2025, 1, 1).add(Duration(days: i % 700));
        b.insert(
          db.entries,
          EntriesCompanion.insert(
            id: 'e$i',
            personId: 'p${i % 200}',
            type: i.isEven ? 'gave' : 'took',
            amountPaise: 1000 + i,
            date: '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
            createdAt: ts + i,
            updatedAt: ts + i,
          ),
        );
      }
    });

    Future<int> time(Future<void> Function() f) async {
      await f(); // warm up
      final sw = Stopwatch()..start();
      await f();
      return sw.elapsedMilliseconds;
    }

    final friends = await time(() async => repo.watchFriends().first);
    final totals = await time(() async => db.watchTotals().first);
    final month = await time(() async =>
        repo.watchEntries(from: DateTime(2026, 11), to: DateTime(2026, 11, 30)).first);
    final ledger = await time(() async =>
        repo.watchEntries(from: DateTime(2025), to: DateTime(2026, 12, 31), personId: 'p7').first);
    // ignore: avoid_print
    print('10k entries: friends ${friends}ms, totals ${totals}ms, month ${month}ms, one ledger ${ledger}ms');
    expect(friends, lessThan(150));
    expect(totals, lessThan(150));
    expect(month, lessThan(150));
    expect(ledger, lessThan(150));
    await db.close();
  });
}
