import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/db/db_connection.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/core/security/db_key.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  var n = 0;
  String id() => 'id-${n++}';
  const t = 1765800000000;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<String> person(String name) async {
    final pid = id();
    await db.into(db.persons).insert(PersonsCompanion.insert(id: pid, name: name, createdAt: t, updatedAt: t));
    return pid;
  }

  Future<void> entry(String pid, String type, int paise, {String? billId}) => db.into(db.entries).insert(
        EntriesCompanion.insert(
          id: id(),
          personId: pid,
          type: type,
          amountPaise: paise,
          date: '2026-12-15',
          billId: Value(billId),
          createdAt: t,
          updatedAt: t,
        ),
      );

  test('balance per friend is gave minus took, in SQL', () async {
    final rahul = await person('Rahul');
    final priya = await person('Priya');
    await entry(rahul, 'gave', 120000);
    await entry(rahul, 'took', 50000);
    await entry(priya, 'took', 35000);

    final b = await db.watchBalances().first;
    expect(b[rahul], const Money(70000));
    expect(b[priya], const Money(-35000));

    final totals = await db.watchTotals().first;
    expect(totals.get, const Money(70000));
    expect(totals.owe, const Money(35000));
    expect(totals.getFrom, 1);
    expect(totals.oweTo, 1);
  });

  test('names are unique ignoring case', () async {
    await person('Rahul');
    expect(() => person('rahul'), throwsA(isA<SqliteException>()));
  });

  test('amount must be above zero and type must be gave or took', () async {
    final pid = await person('Neha');
    expect(() => entry(pid, 'gave', 0), throwsA(isA<SqliteException>()));
    expect(() => entry(pid, 'lent', 100), throwsA(isA<SqliteException>()));
  });

  test('deleting a friend deletes their entries (foreign keys on)', () async {
    final pid = await person('Aman');
    await entry(pid, 'gave', 1000);
    await (db.delete(db.persons)..where((p) => p.id.equals(pid))).go();
    expect(await db.select(db.entries).get(), isEmpty);
  });

  test('one bill entry per friend; deleting the bill deletes its entries', () async {
    final pid = await person('Rahul');
    const bill = 'bill-1';
    await db.into(db.bills).insert(BillsCompanion.insert(
          id: bill,
          note: 'Dinner',
          date: '2026-12-15',
          userIncluded: true,
          userSharePaise: 20000,
          createdAt: t,
          updatedAt: t,
        ));
    await entry(pid, 'gave', 20000, billId: bill);
    expect(() => entry(pid, 'gave', 5000, billId: bill), throwsA(isA<SqliteException>()));
    await (db.delete(db.bills)..where((b) => b.id.equals(bill))).go();
    expect(await db.select(db.entries).get(), isEmpty);
  });

  test('database file is encrypted with SQLCipher', () async {
    final dir = await Directory.systemTemp.createTemp('lenden_db_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.db');
    final key = DbKeyStore.newHexKey();

    final enc = AppDatabase(encryptedExecutor(file, key));
    final cipher = await enc.customSelect('PRAGMA cipher_version').get();
    expect(cipher, isNotEmpty, reason: 'this SQLite build must be SQLCipher');
    await enc.into(enc.settings).insert(SettingsCompanion.insert(key: 'user_name', value: 'Aarav'));
    await enc.close();

    // The raw file must not contain the plain text or the SQLite header.
    final bytes = await file.readAsBytes();
    expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
    expect(String.fromCharCodes(bytes).contains('Aarav'), isFalse);

    // Reopening with the right key works; a wrong key fails.
    final again = AppDatabase(encryptedExecutor(file, key));
    expect((await again.select(again.settings).getSingle()).value, 'Aarav');
    await again.close();
    final wrong = AppDatabase(encryptedExecutor(file, DbKeyStore.newHexKey()));
    expect(() => wrong.select(wrong.settings).get(), throwsA(anything));
    await wrong.close();
  });
}
