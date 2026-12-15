import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/groups/data/groups_repository.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late LendenRepository people;
  late GroupsRepository groups;
  var n = 0;
  const ts = 1765800000000;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    String id() => 'id-${n++}';
    people = LendenRepository(db, clock: () => DateTime(2026, 12, 15), newId: id);
    groups = GroupsRepository(db, people, clock: () => DateTime(2026, 12, 15), newId: id);
  });
  tearDown(() => db.close());

  test('a new group makes new friends and lists its members', () async {
    final r = await people.addPerson('Rahul');
    final gid = await groups.saveGroup(
      name: ' College  gang ',
      iconKind: 'emoji',
      iconValue: '🎓',
      members: <MemberDraft>[
        MemberDraft.existing(r, 'Rahul'),
        const MemberDraft.newFriend('Neha', phone: '+91 98190 77361'),
        const MemberDraft.newFriend('rahul'), // the same name joins Rahul
      ],
    );
    final g = (await groups.group(gid))!;
    expect(g.row.name, 'College gang');
    expect(g.members.map((m) => m.name), <String>['Neha', 'Rahul']);
    expect(g.members.first.phoneKey, '9819077361');

    final list = await groups.watchGroups().first;
    expect(list.single.people, 3, reason: 'two friends and you');
    expect(list.single.net, Money.zero);
    expect(list.single.lastBill, isNull);
  });

  test('group names are unique; editing replaces members', () async {
    final a = await people.addPerson('Amit');
    final b = await people.addPerson('Bina');
    final gid = await groups.saveGroup(
        name: 'Flatmates', iconKind: 'symbol', iconValue: 'home', members: <MemberDraft>[MemberDraft.existing(a, 'Amit')]);
    expect(
      () => groups.saveGroup(name: 'flatmates', iconKind: 'emoji', iconValue: '🏠', members: const <MemberDraft>[]),
      throwsA(isA<DuplicateNameError>()),
    );
    await groups.saveGroup(
        id: gid, name: 'Flatmates', iconKind: 'emoji', iconValue: '🏠', members: <MemberDraft>[MemberDraft.existing(b, 'Bina')]);
    final g = (await groups.group(gid))!;
    expect(g.row.iconValue, '🏠');
    expect(g.members.map((m) => m.name), <String>['Bina']);
  });

  test("a group's net counts only its bills and settlements; deleting keeps the bills", () async {
    final r = await people.addPerson('Rahul');
    final gid = await groups.saveGroup(
        name: 'Goa', iconKind: 'emoji', iconValue: '🏖️', members: <MemberDraft>[MemberDraft.existing(r, 'Rahul')]);
    await db.into(db.bills).insert(BillsCompanion.insert(
        id: 'b1', note: 'Dinner', date: '2026-12-14', userIncluded: true, userSharePaise: 30000,
        groupId: Value(gid), createdAt: ts, updatedAt: ts));
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 'e1', personId: r, type: 'gave', amountPaise: 30000, date: '2026-12-14', billId: const Value('b1'),
        createdAt: ts, updatedAt: ts));
    // A group settlement, and a personal entry that isn't the group's.
    await db.into(db.entries).insert(EntriesCompanion.insert(
        id: 'e2', personId: r, type: 'took', amountPaise: 10000, date: '2026-12-15', isSettlement: const Value(true),
        groupId: Value(gid), createdAt: ts, updatedAt: ts));
    await people.addEntry(EntryDraft(type: EntryType.gave, amount: Money.units(999), date: DateTime(2026, 12, 15), personId: r));

    final g = (await groups.watchGroups().first).single;
    expect(g.net, Money.units(200));
    expect(g.lastBill, DateTime(2026, 12, 14));

    await groups.deleteGroup(gid);
    expect(await groups.watchGroups().first, isEmpty);
    final bill = await (db.select(db.bills)..where((b) => b.id.equals('b1'))).getSingle();
    expect(bill.groupId, isNull);
    expect((await people.friend(r))!.balance, Money.units(300 - 100 + 999));
  });

  test("group view: each member's numbers, bills, settlements and stats", () async {
    final r = await people.addPerson('Rahul');
    final p = await people.addPerson('Priya');
    final gid = await groups.saveGroup(
      name: 'Gang',
      iconKind: 'emoji',
      iconValue: '🎓',
      members: <MemberDraft>[MemberDraft.existing(r, 'Rahul'), MemberDraft.existing(p, 'Priya')],
    );
    Future<void> bill(String id, String date, int you, Map<String, int> shares) async {
      await db.into(db.bills).insert(BillsCompanion.insert(
          id: id, note: id == 'b1' ? 'Dinner' : '', date: date, userIncluded: true, userSharePaise: you * 100,
          groupId: Value(gid), createdAt: ts, updatedAt: ts));
      for (final e in shares.entries) {
        await db.into(db.entries).insert(EntriesCompanion.insert(
            id: '$id-${e.key}', personId: e.key, type: 'gave', amountPaise: e.value * 100, date: date,
            billId: Value(id), createdAt: ts, updatedAt: ts));
      }
    }

    await bill('b1', '2026-12-14', 200, <String, int>{r: 200, p: 350});
    await bill('b2', '2026-12-06', 240, <String, int>{r: 240, p: 240});
    await people.settle(p, Money.units(240), groupId: gid);
    expect(await people.groupNet(gid, p), Money.units(350));
    expect(
      () => people.settle(p, Money.units(351), groupId: gid),
      throwsA(isA<SettleError>()),
      reason: 'only what Priya owes in this group',
    );

    final v = (await groups.groupView(gid))!;
    expect(v.people, 3);
    expect(v.bills.map((b) => (b.title, b.total.paise ~/ 100, b.people)), <Object>[('Dinner', 750, 3), ('Bill', 720, 3)]);
    expect(v.totalSpent, Money.units(1470));
    expect(v.yourShare, Money.units(440));
    expect(v.paidBack, Money.units(240));
    expect(v.net, Money.units(1030 - 240));
    final priya = v.members.firstWhere((m) => m.personId == p);
    expect((priya.billed, priya.bills, priya.paidBack, priya.net), (Money.units(590), 2, Money.units(240), Money.units(350)));
    expect(v.settlements.single.row.groupId, gid);
    expect(v.members.first.personId, r, reason: 'biggest balance first');
  });
}
