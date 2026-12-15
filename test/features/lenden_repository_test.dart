import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late LendenRepository repo;
  var now = DateTime(2026, 12, 15, 20);
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 12, 15, 20);
    repo = LendenRepository(db, clock: () => now, newId: () => 'id-${n++}');
  });
  tearDown(() => db.close());

  EntryDraft draft(EntryType type, int rupees, {String? personId, String? newName, String? note, DateTime? date}) =>
      EntryDraft(
        type: type,
        amount: Money.units(rupees),
        date: date ?? DateTime(2026, 12, 15),
        personId: personId,
        newName: newName,
        note: note,
      );

  test('names are cleaned and unique, ignoring case', () async {
    await repo.addPerson('  Rahul   Sharma ');
    expect((await repo.personByName('rahul sharma'))!.name, 'Rahul Sharma');
    expect(() => repo.addPerson('RAHUL SHARMA'), throwsA(isA<DuplicateNameError>()));
  });

  test('a new name in the form makes the friend; the same name joins them', () async {
    await repo.addEntry(draft(EntryType.gave, 500, newName: 'Rahul'));
    await repo.addEntry(draft(EntryType.took, 200, newName: 'rahul'));
    final friends = await repo.watchFriends().first;
    expect(friends, hasLength(1));
    expect(friends.single.balance, Money.units(300));
  });

  test('friends come A to Z with balance and last entry time', () async {
    final z = await repo.addPerson('Zoya');
    final a = await repo.addPerson('amit');
    await repo.addEntry(draft(EntryType.took, 350, personId: z));
    final friends = await repo.watchFriends().first;
    expect(friends.map((f) => f.name), <String>['amit', 'Zoya']);
    expect(friends.first.id, a);
    expect(friends.first.balance, Money.zero);
    expect(friends.first.lastEntryAt, isNull);
    expect(friends.last.balance, Money.units(-350));
    expect(friends.last.lastEntryAt, now.millisecondsSinceEpoch);
  });

  test('month lists are newest first and can be for one friend', () async {
    final r = await repo.addPerson('Rahul');
    final p = await repo.addPerson('Priya');
    await repo.addEntry(draft(EntryType.gave, 100, personId: r, date: DateTime(2026, 12, 2)));
    await repo.addEntry(draft(EntryType.gave, 200, personId: p, date: DateTime(2026, 12, 9)));
    await repo.addEntry(draft(EntryType.took, 300, personId: r, date: DateTime(2026, 11, 30)));
    final dec = await repo.watchEntries(from: DateTime(2026, 12), to: DateTime(2026, 12, 31)).first;
    expect(dec.map((e) => e.amount.paise ~/ 100), <int>[200, 100]);
    expect(dec.first.personName, 'Priya');
    final rahulDec =
        await repo.watchEntries(from: DateTime(2026, 12), to: DateTime(2026, 12, 31), personId: r).first;
    expect(rahulDec.single.signed, Money.units(100));
  });

  test('the same entry within 10 seconds looks like a double tap', () async {
    final r = await repo.addPerson('Rahul');
    await repo.addEntry(draft(EntryType.gave, 500, personId: r, note: 'Dinner'));
    expect(await repo.isLikelyDoubleTap(draft(EntryType.gave, 500, personId: r, note: 'Dinner')), isTrue);
    expect(await repo.isLikelyDoubleTap(draft(EntryType.gave, 500, newName: 'rahul', note: 'Dinner')), isTrue);
    expect(await repo.isLikelyDoubleTap(draft(EntryType.gave, 500, personId: r)), isFalse, reason: 'note differs');
    expect(await repo.isLikelyDoubleTap(draft(EntryType.took, 500, personId: r, note: 'Dinner')), isFalse);
    now = now.add(const Duration(seconds: 11));
    expect(await repo.isLikelyDoubleTap(draft(EntryType.gave, 500, personId: r, note: 'Dinner')), isFalse);
  });

  test('settling: part, then full; the friend paying back is a took settlement', () async {
    final r = await repo.addPerson('Rahul');
    await repo.addEntry(draft(EntryType.gave, 1200, personId: r));
    final id = await repo.settle(r, Money.units(500));
    final row = (await repo.entry(id))!;
    expect(row.type, 'took');
    expect(row.isSettlement, isTrue);
    expect(row.date, '2026-12-15');
    expect((await repo.friend(r))!.balance, Money.units(700));
    await repo.settle(r, Money.units(700));
    expect((await repo.friend(r))!.balance, Money.zero);
  });

  test('when the user owes, paying back is a gave settlement', () async {
    final p = await repo.addPerson('Priya');
    await repo.addEntry(draft(EntryType.took, 350, personId: p));
    final id = await repo.settle(p, Money.units(200));
    expect((await repo.entry(id))!.type, 'gave');
    expect((await repo.friend(p))!.balance, Money.units(-150));
  });

  test('a settlement must be more than 0 and at most what is owed', () async {
    final r = await repo.addPerson('Rahul');
    expect(
      () => repo.settle(r, Money.units(10)),
      throwsA(isA<SettleError>().having((e) => e.kind, 'kind', SettleErrorKind.nothingOwed)),
    );
    await repo.addEntry(draft(EntryType.gave, 100, personId: r));
    expect(
      () => repo.settle(r, Money.units(101)),
      throwsA(isA<SettleError>().having((e) => e.owed, 'owed', Money.units(100))),
    );
    expect(() => repo.settle(r, Money.zero), throwsA(isA<SettleError>()));
  });

  test('editing a settlement is limited by what was owed before it', () async {
    final r = await repo.addPerson('Rahul');
    await repo.addEntry(draft(EntryType.gave, 1200, personId: r));
    final id = await repo.settle(r, Money.units(500));
    await repo.updateSettlement(id, Money.units(1200));
    expect((await repo.friend(r))!.balance, Money.zero);
    expect(() => repo.updateSettlement(id, Money.units(1201)), throwsA(isA<SettleError>()));
  });

  test('deleting a friend removes their entries and bills left empty', () async {
    final r = await repo.addPerson('Rahul');
    final p = await repo.addPerson('Priya');
    await repo.addEntry(draft(EntryType.gave, 100, personId: r));
    await repo.addEntry(draft(EntryType.took, 50, personId: r));
    const ts = 1765800000000;
    // Bill 1 only has Rahul; bill 2 has Rahul and Priya.
    for (final b in <String>['b1', 'b2']) {
      await db.into(db.bills).insert(BillsCompanion.insert(
          id: b, note: 'Dinner', date: '2026-12-15', userIncluded: true, userSharePaise: 100,
          createdAt: ts, updatedAt: ts));
    }
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 's1', personId: r, type: 'gave', amountPaise: 100, date: '2026-12-15', billId: const Value('b1'),
        createdAt: ts, updatedAt: ts));
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 's2', personId: r, type: 'gave', amountPaise: 100, date: '2026-12-15', billId: const Value('b2'),
        createdAt: ts, updatedAt: ts));
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 's3', personId: p, type: 'gave', amountPaise: 100, date: '2026-12-15', billId: const Value('b2'),
        createdAt: ts, updatedAt: ts));
    expect(await repo.entryCount(r), 4);

    await repo.deletePerson(r);
    expect(await repo.friend(r), isNull);
    expect(await repo.entryCount(r), 0);
    expect((await db.select(db.bills).get()).map((b) => b.id), <String>['b2']);
    expect(await repo.entryCount(p), 1);
  });

  test('edit changes the entry; delete returns it and restore puts it back', () async {
    final r = await repo.addPerson('Rahul');
    final id = await repo.addEntry(draft(EntryType.gave, 500, personId: r));
    await repo.updateEntry(id, draft(EntryType.took, 120, newName: 'Neha'));
    final row = (await repo.entry(id))!;
    expect(row.type, 'took');
    expect(row.amountPaise, 12000);
    expect(row.personId, (await repo.personByName('Neha'))!.id);

    final removed = await repo.deleteEntry(id);
    expect(await repo.entry(id), isNull);
    expect(removed!.bill, isNull);
    await repo.restoreEntry(removed);
    expect((await repo.entry(id))!.amountPaise, 12000);
  });
}
