import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/dates.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';

/// Which way an entry moves money.
/// gave: the user gave, the friend owes. took: the user took, the user owes.
enum EntryType { gave, took }

/// A friend with their all-time net balance.
/// Plus: the friend owes the user. Minus: the user owes the friend.
class Friend {
  const Friend({
    required this.id,
    required this.name,
    this.phone,
    this.phoneKey,
    required this.balance,
    this.lastEntryAt,
  });

  final String id;
  final String name;
  final String? phone;

  /// Last 10 digits of [phone], to match phone contacts.
  final String? phoneKey;
  final Money balance;

  /// created_at of the newest entry with this friend, for Recent.
  final int? lastEntryAt;

  String get firstName => name.split(' ').first;
}

/// One entry for a list, with what the tile needs to say.
class EntryItem {
  const EntryItem({required this.row, required this.personName, this.billNote, this.billGroupId});

  final EntryRow row;
  final String personName;

  /// The bill's note when this entry is someone's share of a split bill.
  final String? billNote;

  /// The group of this share's bill, if any (a Bill tile opens it).
  final String? billGroupId;

  String get id => row.id;
  EntryType get type => row.type == 'gave' ? EntryType.gave : EntryType.took;
  Money get amount => Money(row.amountPaise);
  DateTime get date => LdDates.fromDb(row.date);

  /// Plus for gave, minus for took.
  Money get signed => type == EntryType.gave ? amount : -amount;
}

/// What the Lenden form saves. Exactly one of [personId] or [newName] is set.
class EntryDraft {
  const EntryDraft({
    required this.type,
    required this.amount,
    required this.date,
    this.personId,
    this.newName,
    this.newPhone,
    this.title,
    this.note,
  });

  final EntryType type;
  final Money amount;
  final DateTime date;
  final String? personId;
  final String? newName;

  /// The phone number of a new friend picked from phone contacts.
  final String? newPhone;
  final String? title;
  final String? note;
}

/// What [LendenRepository.deleteEntry] removed.
class DeletedEntry {
  const DeletedEntry(this.entry, this.bill);
  final EntryRow entry;

  /// The bill, when this was its last share.
  final BillRow? bill;
}

/// A friend's name is already taken by another friend (names are unique).
class DuplicateNameError implements Exception {
  const DuplicateNameError(this.name);
  final String name;
}

/// Why a settlement can't be saved.
class SettleError implements Exception {
  const SettleError.noFriend() : kind = SettleErrorKind.noFriend, owed = null;
  const SettleError.nothingOwed() : kind = SettleErrorKind.nothingOwed, owed = null;
  const SettleError.notPositive() : kind = SettleErrorKind.notPositive, owed = null;
  const SettleError.moreThanOwed(Money this.owed) : kind = SettleErrorKind.moreThanOwed;

  final SettleErrorKind kind;
  final Money? owed;
}

enum SettleErrorKind { noFriend, nothingOwed, notPositive, moreThanOwed }

/// Friends and entries: everything the personal lenden screens read and write.
class LendenRepository {
  LendenRepository(this.db, {DateTime Function()? clock, String Function()? newId})
      : _clock = clock ?? DateTime.now,
        _newId = newId ?? const Uuid().v4;

  final AppDatabase db;
  final DateTime Function() _clock;
  final String Function() _newId;

  static const int maxName = 40;
  static const int maxTitle = 60;
  static const int maxNote = 100;

  /// Trims and collapses spaces, so "  Rahul   Sharma " is "Rahul Sharma".
  static String cleanName(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String? _cleanOptional(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  Expression<int> get _net => const CustomExpression<int>(
        "COALESCE(SUM(CASE entries.type WHEN 'gave' THEN entries.amount_paise ELSE -entries.amount_paise END), 0)",
      );
  Expression<int> get _last => db.entries.createdAt.max();

  JoinedSelectStatement<HasResultSet, dynamic> _friendsQuery() {
    return db.select(db.persons).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(db.entries, db.entries.personId.equalsExp(db.persons.id), useColumns: false),
    ])
      ..addColumns(<Expression<Object>>[_net, _last])
      ..groupBy(<Expression<Object>>[db.persons.id]);
  }

  Friend _friend(TypedResult r) {
    final p = r.readTable(db.persons);
    return Friend(
      id: p.id,
      name: p.name,
      phone: p.phone,
      phoneKey: p.phoneKey,
      balance: Money(r.read(_net) ?? 0),
      lastEntryAt: r.read(_last),
    );
  }

  /// Every friend A to Z, with balances.
  Stream<List<Friend>> watchFriends() {
    final q = _friendsQuery()..orderBy(<OrderingTerm>[OrderingTerm.asc(db.persons.name.collate(Collate.noCase))]);
    return q.watch().map((rows) => rows.map(_friend).toList());
  }

  /// One friend with balance; null once deleted.
  Stream<Friend?> watchFriend(String id) {
    final q = _friendsQuery()..where(db.persons.id.equals(id));
    return q.watchSingleOrNull().map((r) => r == null ? null : _friend(r));
  }

  /// One friend with balance, read once (safe inside a transaction).
  Future<Friend?> friend(String id) async {
    final r = await (_friendsQuery()..where(db.persons.id.equals(id))).getSingleOrNull();
    return r == null ? null : _friend(r);
  }

  /// Entries from [from] to [to] (inclusive days), newest first; only one
  /// friend's when [personId] is given.
  Stream<List<EntryItem>> watchEntries({required DateTime from, required DateTime to, String? personId}) {
    final q = db.select(db.entries).join(<Join<HasResultSet, dynamic>>[
      innerJoin(db.persons, db.persons.id.equalsExp(db.entries.personId)),
      leftOuterJoin(db.bills, db.bills.id.equalsExp(db.entries.billId)),
    ])
      ..where(db.entries.date.isBetweenValues(LdDates.toDb(from), LdDates.toDb(to)))
      ..orderBy(<OrderingTerm>[OrderingTerm.desc(db.entries.date), OrderingTerm.desc(db.entries.createdAt)]);
    if (personId != null) q.where(db.entries.personId.equals(personId));
    return q.watch().map(
          (rows) => <EntryItem>[
            for (final r in rows)
              EntryItem(
                row: r.readTable(db.entries),
                personName: r.readTable(db.persons).name,
                // A bill without a title stores '' as its note.
                billGroupId: r.readTableOrNull(db.bills)?.groupId,
                billNote: switch (r.readTableOrNull(db.bills)?.note) {
                  '' => null,
                  final n => n,
                },
              ),
          ],
        );
  }

  /// The days that have entries, for the calendar's dots.
  Stream<Set<String>> watchEntryDates({required DateTime from, required DateTime to, String? personId}) {
    final q = db.selectOnly(db.entries, distinct: true)
      ..addColumns(<Expression<Object>>[db.entries.date])
      ..where(db.entries.date.isBetweenValues(LdDates.toDb(from), LdDates.toDb(to)));
    if (personId != null) q.where(db.entries.personId.equals(personId));
    return q.watch().map((rows) => <String>{for (final r in rows) r.read(db.entries.date)!});
  }

  Future<EntryRow?> entry(String id) =>
      (db.select(db.entries)..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<PersonRow?> personByPhone(String phone) async {
    final key = phoneKey(phone);
    if (key == null) return null;
    final rows = await (db.select(db.persons)..where((p) => p.phoneKey.equals(key))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<PersonRow?> personByName(String name) => (db.select(db.persons)
        ..where((p) => p.name.collate(Collate.noCase).equals(cleanName(name))))
      .getSingleOrNull();

  /// Adds a friend by name. Throws [DuplicateNameError] if the name is taken.
  Future<String> addPerson(String name, {String? phone}) async {
    final clean = cleanName(name);
    if (await personByName(clean) != null) throw DuplicateNameError(clean);
    final now = _clock().millisecondsSinceEpoch;
    final id = _newId();
    await db.into(db.persons).insert(PersonsCompanion.insert(
          id: id,
          name: clean,
          phone: Value(phone),
          phoneKey: Value(phone == null ? null : phoneKey(phone)),
          createdAt: now,
          updatedAt: now,
        ));
    return id;
  }

  /// Last 10 digits, so +91 98765 43210 and 098765-43210 match (TRD Contacts).
  static String? phoneKey(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    return digits.length <= 10 ? digits : digits.substring(digits.length - 10);
  }

  /// True when the very same entry (friend, type, amount, note) was saved in
  /// the last 10 seconds: probably a double tap (PRD "Duplicate entries").
  Future<bool> isLikelyDoubleTap(EntryDraft d) async {
    final personId = d.personId ?? (d.newName == null ? null : (await personByName(d.newName!))?.id);
    if (personId == null) return false;
    final since = _clock().millisecondsSinceEpoch - 10000;
    final note = _cleanOptional(d.note);
    final q = db.select(db.entries)
      ..where((e) =>
          e.personId.equals(personId) &
          e.type.equals(d.type.name) &
          e.amountPaise.equals(d.amount.paise) &
          e.createdAt.isBiggerOrEqualValue(since) &
          (note == null ? e.note.isNull() : e.note.equals(note)));
    return (await q.get()).isNotEmpty;
  }

  /// Saves a new entry, first adding the friend if [EntryDraft.newName] is
  /// set (or joining the friend with that name). Returns the entry id.
  Future<String> addEntry(EntryDraft d) {
    return db.transaction(() async {
      final personId = d.personId ?? await personFor(d.newName!, phone: d.newPhone);
      final now = _clock().millisecondsSinceEpoch;
      final id = _newId();
      await db.into(db.entries).insert(EntriesCompanion.insert(
            id: id,
            personId: personId,
            type: d.type.name,
            amountPaise: d.amount.paise,
            date: LdDates.toDb(d.date),
            title: Value(_cleanOptional(d.title)),
            note: Value(_cleanOptional(d.note)),
            createdAt: now,
            updatedAt: now,
          ));
      return id;
    });
  }

  /// Changes an entry; the friend can change too (or be new).
  Future<void> updateEntry(String id, EntryDraft d) {
    return db.transaction(() async {
      final personId = d.personId ?? await personFor(d.newName!, phone: d.newPhone);
      await (db.update(db.entries)..where((e) => e.id.equals(id))).write(EntriesCompanion(
        personId: Value(personId),
        type: Value(d.type.name),
        amountPaise: Value(d.amount.paise),
        date: Value(LdDates.toDb(d.date)),
        title: Value(_cleanOptional(d.title)),
        note: Value(_cleanOptional(d.note)),
        updatedAt: Value(_clock().millisecondsSinceEpoch),
      ));
    });
  }

  /// The friend for a typed name or picked contact: the same number first,
  /// then the same name, else a new friend.
  Future<String> personFor(String name, {String? phone}) async {
    final byPhone = phone == null ? null : await personByPhone(phone);
    if (byPhone != null) return byPhone.id;
    final byName = await personByName(name);
    return byName?.id ?? await addPerson(name, phone: phone);
  }

  /// Deletes an entry and returns what went, so Undo can put it back. A
  /// bill share goes like an untick; if no one is left in the bill, the
  /// bill goes too (TRD "Delete aur Undo").
  Future<DeletedEntry?> deleteEntry(String id) {
    return db.transaction(() async {
      final row = await entry(id);
      if (row == null) return null;
      await (db.delete(db.entries)..where((e) => e.id.equals(id))).go();
      BillRow? bill;
      if (row.billId != null) {
        final left = await (db.select(db.entries)..where((e) => e.billId.equals(row.billId!))).get();
        if (left.isEmpty) {
          bill = await (db.select(db.bills)..where((b) => b.id.equals(row.billId!))).getSingleOrNull();
          await (db.delete(db.bills)..where((b) => b.id.equals(row.billId!))).go();
        }
      }
      return DeletedEntry(row, bill);
    });
  }

  /// Records a settlement: the friend paid the user back (when they owed),
  /// or the user paid the friend back (when the user owed). [amount] must be
  /// more than 0 and at most what is owed. Returns the entry id.
  ///
  /// With [groupId] (Settle up on a group, TRD entries.group_id) the limit and
  /// the direction come from what this friend owes inside that group.
  Future<String> settle(String personId, Money amount, {DateTime? date, String? groupId}) {
    return db.transaction(() async {
      final f = await friend(personId);
      if (f == null) throw const SettleError.noFriend();
      final owed = groupId == null ? f.balance : await groupNet(groupId, personId);
      _checkSettle(amount, owed.abs());
      final now = _clock();
      final id = _newId();
      await db.into(db.entries).insert(EntriesCompanion.insert(
            id: id,
            personId: personId,
            // The friend paying back is money the user took, and the other way.
            type: owed.isPositive ? EntryType.took.name : EntryType.gave.name,
            amountPaise: amount.paise,
            date: LdDates.toDb(date ?? now),
            isSettlement: const Value(true),
            groupId: Value(groupId),
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ));
      return id;
    });
  }

  /// A friend's net inside one group: its bills and its settlements only.
  Future<Money> groupNet(String groupId, String personId) async {
    final r = await _groupNetQuery(groupId, personId).getSingle();
    return Money(r.read<int>('net'));
  }

  Stream<Money> watchGroupNet(String groupId, String personId) =>
      _groupNetQuery(groupId, personId).watchSingle().map((r) => Money(r.read<int>('net')));

  Selectable<QueryRow> _groupNetQuery(String groupId, String personId) => db.customSelect(
        '''
SELECT COALESCE(SUM(CASE e.type WHEN 'gave' THEN e.amount_paise ELSE -e.amount_paise END), 0) AS net
FROM entries e LEFT JOIN bills b ON b.id = e.bill_id
WHERE (b.group_id = ?1 OR e.group_id = ?1) AND e.person_id = ?2''',
        variables: <Variable<Object>>[Variable<String>(groupId), Variable<String>(personId)],
        readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{db.entries, db.bills},
      );

  /// Changes a settlement's amount. The limit is what was owed before it.
  Future<void> updateSettlement(String id, Money amount) {
    return db.transaction(() async {
      final row = await entry(id);
      if (row == null || !row.isSettlement) throw const SettleError.noFriend();
      final f = await friend(row.personId);
      final signed = row.type == EntryType.gave.name ? row.amountPaise : -row.amountPaise;
      _checkSettle(amount, Money(f!.balance.paise - signed).abs());
      await (db.update(db.entries)..where((e) => e.id.equals(id))).write(EntriesCompanion(
        amountPaise: Value(amount.paise),
        updatedAt: Value(_clock().millisecondsSinceEpoch),
      ));
    });
  }

  static void _checkSettle(Money amount, Money owed) {
    if (owed.isZero) throw const SettleError.nothingOwed();
    if (!amount.isPositive) throw const SettleError.notPositive();
    if (amount > owed) throw SettleError.moreThanOwed(owed);
  }

  /// How many entries a friend has (for the delete warning).
  Future<int> entryCount(String personId) async {
    final n = db.entries.id.count();
    final q = db.selectOnly(db.entries)
      ..addColumns(<Expression<Object>>[n])
      ..where(db.entries.personId.equals(personId));
    return (await q.getSingle()).read(n) ?? 0;
  }

  /// Deletes a friend with all their entries and group places (the tables
  /// cascade). A split bill left with no one in it goes too, as when its
  /// last share is deleted (TRD "Delete aur Undo").
  Future<void> deletePerson(String id) {
    return db.transaction(() async {
      await (db.delete(db.persons)..where((p) => p.id.equals(id))).go();
      await db.customUpdate(
        'DELETE FROM bills WHERE id NOT IN (SELECT bill_id FROM entries WHERE bill_id IS NOT NULL)',
        updates: <TableInfo<Table, Object?>>{db.bills},
        updateKind: UpdateKind.delete,
      );
    });
  }

  /// Puts a deleted entry (and its bill, if that went too) back, same ids.
  Future<void> restoreEntry(DeletedEntry d) => db.transaction(() async {
        if (d.bill != null) await db.into(db.bills).insert(d.bill!);
        await db.into(db.entries).insert(d.entry);
      });
}
