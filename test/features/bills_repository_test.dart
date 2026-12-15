import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:lenden/features/split/data/bills_repository.dart';
import 'package:lenden/features/split/logic/split_engine.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late LendenRepository people;
  late BillsRepository bills;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    String id() => 'id-${n++}';
    people = LendenRepository(db, clock: () => DateTime(2026, 12, 15), newId: id);
    bills = BillsRepository(db, people, clock: () => DateTime(2026, 12, 15), newId: id);
  });
  tearDown(() => db.close());

  Future<List<EntryRow>> sharesOf(String billId) =>
      (db.select(db.entries)..where((e) => e.billId.equals(billId))).get();

  test('save: the bill holds your share, each friend gets a gave entry', () async {
    final r = await people.addPerson('Rahul');
    final p = await people.addPerson('Priya');
    final split = SplitState.start(total: Money.units(900), friendIds: <String>[r, p]).setShare(p, Money.units(400));
    final id = await bills.saveBill(BillDraft(split: split, date: DateTime(2026, 12, 14), title: 'Dinner', note: 'Pizza place'));

    final bill = await (db.select(db.bills)..where((b) => b.id.equals(id))).getSingle();
    expect(bill.note, 'Dinner');
    expect(bill.userSharePaise, 30000);
    final shares = await sharesOf(id);
    expect(shares.map((e) => (e.personId, e.type, e.amountPaise, e.shareLocked, e.title, e.note)).toSet(), <Object>{
      (r, 'gave', 30000, false, 'Dinner', 'Pizza place'),
      (p, 'gave', 40000, true, 'Dinner', 'Pizza place'),
    });
    expect((await people.friend(r))!.balance, Money.units(300));
  });

  test('a friend added just for the bill is made on save', () async {
    final split = SplitState.start(total: Money.units(500), friendIds: <String>['new:Neha']);
    final id = await bills.saveBill(BillDraft(
      split: split,
      date: DateTime(2026, 12, 15),
      newFriends: const <NewBillFriend>[NewBillFriend(tempId: 'new:Neha', name: 'Neha', phone: '98190 77361')],
    ));
    final neha = (await people.personByName('Neha'))!;
    expect(neha.phoneKey, '9819077361');
    expect((await sharesOf(id)).single.personId, neha.id);
  });

  test('edit keeps entry ids, removes the unticked, loads back the same split', () async {
    final r = await people.addPerson('Rahul');
    final p = await people.addPerson('Priya');
    final id = await bills.saveBill(BillDraft(
      split: SplitState.start(total: Money.units(900), friendIds: <String>[r, p]),
      date: DateTime(2026, 12, 14),
    ));
    final rahulEntry = (await sharesOf(id)).firstWhere((e) => e.personId == r).id;

    final loaded = (await bills.loadBill(id))!;
    expect(loaded.split.total, Money.units(900));
    expect(loaded.title, isNull);
    final edited = loaded.split.setIncluded(p, false);
    await bills.saveBill(BillDraft(id: id, split: edited, date: loaded.date, title: 'Lunch'));

    final shares = await sharesOf(id);
    expect(shares.single.id, rahulEntry);
    expect(shares.single.amountPaise, 45000);
    expect((await people.friend(p))!.balance, Money.zero);
    expect((await bills.loadBill(id))!.title, 'Lunch');
  });

  test("a group's members not in the bill load back unticked", () async {
    const ts = 1765800000000;
    final r = await people.addPerson('Rahul');
    final a = await people.addPerson('Amit');
    await db.into(db.groups).insert(GroupsCompanion.insert(
        id: 'g', name: 'Gang', iconKind: 'emoji', iconValue: '🎓', createdAt: ts, updatedAt: ts));
    for (final pid in <String>[r, a]) {
      await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(groupId: 'g', personId: pid));
    }
    final split = SplitState.start(total: Money.units(800), friendIds: const <String>[]).chooseGroup(<String>[r, a]).setIncluded(a, false);
    final id = await bills.saveBill(BillDraft(split: split, date: DateTime(2026, 12, 15), groupId: 'g'));
    final loaded = (await bills.loadBill(id))!;
    expect(loaded.split.participant(a)!.included, isFalse);
    expect(loaded.split.participant(r)!.share, Money.units(400));
  });

  test('a split that cannot be saved is refused before writing', () async {
    final split = SplitState.start(total: Money.units(100), friendIds: const <String>[]);
    expect(() => bills.saveBill(BillDraft(split: split, date: DateTime(2026, 12, 15))), throwsA(isA<SplitError>()));
    expect(await db.select(db.bills).get(), isEmpty);
  });

  test("deleting a bill's last share deletes the bill; undo brings both back", () async {
    final r = await people.addPerson('Rahul');
    final id = await bills.saveBill(BillDraft(
      split: SplitState.start(total: Money.units(400), friendIds: <String>[r]),
      date: DateTime(2026, 12, 15),
    ));
    final share = (await sharesOf(id)).single;
    final removed = (await people.deleteEntry(share.id))!;
    expect(removed.bill!.id, id);
    expect(await db.select(db.bills).get(), isEmpty);
    await people.restoreEntry(removed);
    expect((await sharesOf(id)).single.id, share.id);
  });

  test('bill view: shares by name, total from the parts, live after a change', () async {
    final r = await people.addPerson('Rahul');
    final p = await people.addPerson('Priya');
    final id = await bills.saveBill(BillDraft(
      split: SplitState.start(total: Money.units(900), friendIds: <String>[r, p]).setShare(p, Money.units(400)),
      date: DateTime(2026, 12, 14),
      title: 'Dinner',
      note: 'Pizza',
    ));
    final v = (await bills.billView(id))!;
    expect(v.title, 'Dinner');
    expect(v.note, 'Pizza');
    expect(v.total, Money.units(1000));
    expect(v.userShare, Money.units(300));
    expect(v.friendsTotal, Money.units(700));
    expect(v.people, 3);
    expect(v.shares.map((s) => (s.name, s.share.paise ~/ 100, s.locked)), <Object>[('Rahul', 300, false), ('Priya', 400, true)]);

    final stream = bills.watchBill(id);
    expect((await stream.first)!.total, Money.units(1000));
    await bills.deleteBill(id);
    expect(await stream.first, isNull);
  });
}
