import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/groups/data/groups_repository.dart';
import 'package:lenden/features/import_export/data/backup_csv.dart';
import 'package:lenden/features/import_export/data/backup_repository.dart';
import 'package:lenden/features/lenden/data/lenden_repository.dart';
import 'package:lenden/features/split/data/bills_repository.dart';
import 'package:lenden/features/split/logic/split_engine.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late LendenRepository people;
  late BackupRepository backup;
  var n = 0;
  String id() => 'id-${n++}';
  DateTime clock() => DateTime(2026, 12, 16, 10);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    people = LendenRepository(db, clock: clock, newId: id);
    backup = BackupRepository(db, clock: clock, newId: id);
  });
  tearDown(() => db.close());

  /// Rahul (with a phone), Priya, a group, a bill with a title, a lent entry
  /// with a comma and quotes in the note, and a group settlement.
  Future<void> seed() async {
    final r = await people.addPerson('Rahul', phone: '+91 98765 43210');
    final p = await people.addPerson('Priya');
    final groups = GroupsRepository(db, people, clock: clock, newId: id);
    final g = await groups.saveGroup(
      name: 'Gang',
      iconKind: 'symbol',
      iconValue: 'flight',
      members: <MemberDraft>[MemberDraft.existing(r, 'Rahul'), MemberDraft.existing(p, 'Priya')],
    );
    final bills = BillsRepository(db, people, clock: clock, newId: id);
    await bills.saveBill(BillDraft(
      split: SplitState.start(total: Money.units(900), friendIds: <String>[r, p]).setShare(p, Money.units(350)),
      date: DateTime(2026, 12, 14),
      title: 'Dinner',
      groupId: g,
    ));
    await people.addEntry(EntryDraft(
      type: EntryType.gave,
      amount: const Money(12345),
      date: DateTime(2026, 12, 10),
      personId: r,
      title: 'Cab',
      note: 'Airport, then "home"',
    ));
    await people.settle(p, Money.units(100), groupId: g);
  }

  test('export starts with the BOM, the header and the meta row; the name is dated', () async {
    await seed();
    final csv = await backup.exportCsv();
    expect(csv.startsWith('﻿record_type,id,name,'), isTrue);
    expect(csv.split('\r\n')[1].startsWith('meta,lenden-csv-v1,'), isTrue);
    expect(csv, contains('"Airport, then ""home"""'));
    expect(csv, contains(',123.45,'));
    expect(BackupCsv.fileName(DateTime(2026, 12, 6)), 'lenden-backup-2026-12-06.csv');
  });

  test('round trip: export, wipe, Replace all gives back exactly the same data', () async {
    await seed();
    final before = await backup.readAll();
    final csv = await backup.exportCsv();

    final parsed = BackupCsv.decode(csv);
    expect(parsed.errors, isEmpty);
    await backup.replaceAll(parsed);
    final after = await backup.readAll();

    String dump(BackupData d) => <Object>[
          d.persons.map((x) => x.toJson()).toList(),
          d.groups.map((x) => x.toJson()).toList(),
          d.members.map((x) => x.toJson()).toList(),
          d.bills.map((x) => x.toJson()).toList(),
          d.entries.map((x) => x.toJson()).toList(),
        ].toString();
    expect(dump(after), dump(before));
  });

  test('Merge: same rows skip, edited rows are "changed", new rows add', () async {
    await seed();
    final csv = await backup.exportCsv();
    // After the export: one entry is edited in the app, and one is deleted.
    final entries = await db.select(db.entries).get();
    final cab = entries.firstWhere((e) => e.title == 'Cab');
    await (db.update(db.entries)..where((e) => e.id.equals(cab.id))).write(const EntriesCompanion(amountPaise: Value(99900)));
    final settlement = entries.firstWhere((e) => e.isSettlement);
    await (db.delete(db.entries)..where((e) => e.id.equals(settlement.id))).go();

    final plan = await backup.plan(BackupCsv.decode(csv));
    expect(plan.count(ImportStatus.same), 2, reason: 'the two bill shares');
    expect(plan.count(ImportStatus.changed), 1);
    expect(plan.count(ImportStatus.added), 1, reason: 'the deleted settlement comes back');
    expect(plan.newPersons, isEmpty);

    // Keep the app's version of the changed one.
    var s = await backup.merge(plan);
    expect((s.added, s.skipped, s.changed), (1, 3, 0));
    expect((await people.entry(cab.id))!.amountPaise, 99900);

    // Or take the file's.
    final again = await backup.plan(BackupCsv.decode(csv));
    s = await backup.merge(again, useFile: {again.changed.single.file.line});
    expect((await people.entry(cab.id))!.amountPaise, 12345);
    expect(s.changed, 1);
  });

  test('hand-made CSV: names make or join friends; a same-day same-amount row is a maybe duplicate', () async {
    final r = await people.addPerson('Rahul');
    await people.addEntry(EntryDraft(type: EntryType.gave, amount: Money.units(200), date: DateTime(2026, 12, 1), personId: r));
    const csv = 'record_type,person_name,type,amount,date,note\r\n'
        'entry,rahul,gave,200,2026-12-01,Tea\r\n'
        'entry,Neha,took,50.5,2026-12-02,\r\n';
    final parsed = BackupCsv.decode(csv);
    expect(parsed.errors, isEmpty);
    final plan = await backup.plan(parsed);
    expect(plan.maybeDuplicates.single.file.personName.toLowerCase(), 'rahul');
    expect(plan.count(ImportStatus.added), 1);
    expect(plan.newPersons.values.single.name, 'Neha');

    final s = await backup.merge(plan, skip: {plan.maybeDuplicates.single.file.line});
    expect((s.added, s.skipped, s.friends), (1, 1, 1));
    final neha = (await people.personByName('Neha'))!;
    expect((await people.friend(neha.id))!.balance, const Money(-5050));
  });

  test('bad rows are listed with their line and nothing is imported', () async {
    const csv = 'record_type,id,person_name,type,amount,date\r\n'
        'meta,lenden-csv-v1,,,,\r\n'
        'entry,,Rahul,lent,200,2026-12-01\r\n'
        'entry,,Rahul,gave,abc,2026-12-01\r\n'
        'entry,,Rahul,gave,10,2026-02-30\r\n'
        'thing,,,,,\r\n';
    final parsed = BackupCsv.decode(csv);
    expect(parsed.ok, isFalse);
    expect(parsed.errors.map((e) => e.line), <int>[3, 4, 5, 6]);
    expect(parsed.errors.first.message, contains('gave or took'));
  });

  test('a file that is not a LenDen backup is refused', () {
    final parsed = BackupCsv.decode('name,amount\r\nRahul,200\r\n');
    expect(parsed.ok, isFalse);
    expect(parsed.errors.first.message, contains("isn't a LenDen backup"));
  });
}
