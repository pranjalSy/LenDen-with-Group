import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/dates.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../lenden/data/lenden_repository.dart';
import '../logic/split_engine.dart';

/// A friend added to a bill who isn't a LenDen friend yet. The split uses
/// [tempId] as their id until the bill is saved and they are made.
class NewBillFriend {
  const NewBillFriend({required this.tempId, required this.name, this.phone});

  final String tempId;
  final String name;
  final String? phone;

  static const String prefix = 'new:';
  static bool isTemp(String? id) => id != null && id.startsWith(prefix);
}

/// What the Group form saves.
class BillDraft {
  const BillDraft({
    this.id,
    required this.split,
    required this.date,
    this.title,
    this.note,
    this.groupId,
    this.newFriends = const <NewBillFriend>[],
  });

  /// Null for a new bill.
  final String? id;
  final SplitState split;
  final DateTime date;

  /// Stored as the bill's note (bills.note); also each share's title.
  final String? title;

  /// Each friend's entry note.
  final String? note;
  final String? groupId;
  final List<NewBillFriend> newFriends;
}

/// A saved bill read back for editing.
class LoadedBill {
  const LoadedBill({required this.row, required this.split, this.note});

  final BillRow row;
  final SplitState split;
  final String? note;

  String? get title => row.note.isEmpty ? null : row.note;
  DateTime get date => LdDates.fromDb(row.date);
}

/// One friend's share in a saved bill.
class BillShare {
  const BillShare({required this.entryId, required this.personId, required this.name, required this.share, this.locked = false});

  final String entryId;
  final String personId;
  final String name;
  final Money share;
  final bool locked;
}

/// A saved bill as Bill detail shows it.
class BillView {
  const BillView({required this.row, required this.shares, this.group, this.note});

  final BillRow row;
  final List<BillShare> shares;
  final GroupRow? group;
  final String? note;

  String? get title => row.note.isEmpty ? null : row.note;
  DateTime get date => LdDates.fromDb(row.date);
  Money get userShare => Money(row.userIncluded ? row.userSharePaise : 0);
  Money get friendsTotal => shares.fold(Money.zero, (a, s) => a + s.share);

  /// What the user paid: never stored, always the user's share + the shares.
  Money get total => userShare + friendsTotal;

  /// People in the bill, the user included when ticked.
  int get people => shares.length + (row.userIncluded ? 1 : 0);
}

/// Split bills (TRD "Split engine" Save). A bill's total is never stored:
/// it is the user's share plus the friends' entries.
class BillsRepository {
  BillsRepository(this.db, this.people, {DateTime Function()? clock, String Function()? newId})
      : _clock = clock ?? DateTime.now,
        _newId = newId ?? const Uuid().v4;

  final AppDatabase db;
  final LendenRepository people;
  final DateTime Function() _clock;
  final String Function() _newId;

  static const int maxTitle = 60;
  static const int maxNote = 100;

  static String? _clean(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// Saves the bill and one 'gave' entry per ticked friend, all or nothing.
  /// On an edit, each friend keeps their entry id; an unticked friend's
  /// entry is deleted. Throws [SplitError] when the split can't be saved.
  Future<String> saveBill(BillDraft d) {
    d.split.checkForSave();
    return db.transaction(() async {
      final now = _clock().millisecondsSinceEpoch;
      final id = d.id ?? _newId();
      final title = _clean(d.title);
      final note = _clean(d.note);
      final user = d.split.user;
      final bill = BillsCompanion(
        id: Value(id),
        note: Value(title ?? ''),
        date: Value(LdDates.toDb(d.date)),
        userIncluded: Value(user.included),
        userSharePaise: Value(user.included ? user.share.paise : 0),
        userShareLocked: Value(user.included && user.locked),
        groupId: Value(d.groupId),
        updatedAt: Value(now),
      );
      if (d.id == null) {
        await db.into(db.bills).insert(bill.copyWith(createdAt: Value(now)));
      } else {
        await (db.update(db.bills)..where((b) => b.id.equals(id))).write(bill);
      }

      // Real ids for friends added just for this bill.
      final real = <String, String>{
        for (final f in d.newFriends) f.tempId: await people.personFor(f.name, phone: f.phone),
      };
      final existing = {
        for (final e in await (db.select(db.entries)..where((e) => e.billId.equals(id))).get()) e.personId: e,
      };
      final keep = <String>{};
      for (final p in d.split.includedFriends) {
        final pid = real[p.personId] ?? p.personId!;
        keep.add(pid);
        final old = existing[pid];
        final values = EntriesCompanion(
          amountPaise: Value(p.share.paise),
          date: Value(LdDates.toDb(d.date)),
          title: Value(title),
          note: Value(note),
          shareLocked: Value(p.locked),
          updatedAt: Value(now),
        );
        if (old == null) {
          await db.into(db.entries).insert(values.copyWith(
                id: Value(_newId()),
                personId: Value(pid),
                type: const Value('gave'),
                billId: Value(id),
                createdAt: Value(now),
              ));
        } else {
          await (db.update(db.entries)..where((e) => e.id.equals(old.id))).write(values);
        }
      }
      for (final e in existing.values) {
        if (!keep.contains(e.personId)) await (db.delete(db.entries)..where((x) => x.id.equals(e.id))).go();
      }
      return id;
    });
  }

  /// A bill as the Group form needs it. Members of its group who aren't in
  /// the bill come back unticked.
  Future<LoadedBill?> loadBill(String id) async {
    final row = await (db.select(db.bills)..where((b) => b.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final entries = await (db.select(db.entries)
          ..where((e) => e.billId.equals(id))
          ..orderBy(<OrderingTerm Function($EntriesTable)>[(e) => OrderingTerm.asc(e.createdAt)]))
        .get();
    final inBill = {for (final e in entries) e.personId};
    final groupOnly = row.groupId == null
        ? const <String>[]
        : await (db.select(db.groupMembers)..where((m) => m.groupId.equals(row.groupId!)))
            .map((m) => m.personId)
            .get();
    final participants = <Participant>[
      Participant(
        included: row.userIncluded,
        locked: row.userShareLocked,
        share: Money(row.userIncluded ? row.userSharePaise : 0),
      ),
      for (final e in entries) Participant(personId: e.personId, locked: e.shareLocked, share: Money(e.amountPaise)),
      for (final pid in groupOnly)
        if (!inBill.contains(pid)) Participant(personId: pid, included: false),
    ];
    final total = participants.fold(Money.zero, (a, p) => a + p.share);
    return LoadedBill(
      row: row,
      split: SplitState.raw(total: total, participants: participants),
      note: entries.isEmpty ? null : entries.first.note,
    );
  }

  /// A bill with its shares, live: any change to bills, entries, people or
  /// groups reloads it. Null once the bill is gone.
  Stream<BillView?> watchBill(String id) {
    return db
        .customSelect('SELECT 1', readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          db.bills,
          db.entries,
          db.persons,
          db.groups,
        })
        .watch()
        .asyncMap((_) => billView(id));
  }

  Future<BillView?> billView(String id) async {
    final row = await (db.select(db.bills)..where((b) => b.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final q = db.select(db.entries).join(<Join<HasResultSet, dynamic>>[
      innerJoin(db.persons, db.persons.id.equalsExp(db.entries.personId)),
    ])
      ..where(db.entries.billId.equals(id))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(db.entries.createdAt)]);
    final rows = await q.get();
    final group = row.groupId == null
        ? null
        : await (db.select(db.groups)..where((g) => g.id.equals(row.groupId!))).getSingleOrNull();
    final entries = [for (final r in rows) r.readTable(db.entries)];
    return BillView(
      row: row,
      group: group,
      note: entries.isEmpty ? null : entries.first.note,
      shares: <BillShare>[
        for (final r in rows)
          BillShare(
            entryId: r.readTable(db.entries).id,
            personId: r.readTable(db.persons).id,
            name: r.readTable(db.persons).name,
            share: Money(r.readTable(db.entries).amountPaise),
            locked: r.readTable(db.entries).shareLocked,
          ),
      ],
    );
  }

  /// Deletes a whole bill with every share (entries cascade).
  Future<void> deleteBill(String id) => (db.delete(db.bills)..where((b) => b.id.equals(id))).go();
}
