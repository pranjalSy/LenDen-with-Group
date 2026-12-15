import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/dates.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../lenden/data/lenden_repository.dart';

/// A group for the Groups tab (screen 6).
class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.iconKind,
    required this.iconValue,
    required this.memberCount,
    required this.net,
    this.lastBill,
  });

  final String id;
  final String name;

  /// 'emoji' or 'symbol'.
  final String iconKind;
  final String iconValue;

  /// Friends in the group (the user is always in too).
  final int memberCount;

  /// From this group's bills and settlements only: plus means the user gets.
  final Money net;
  final DateTime? lastBill;

  int get people => memberCount + 1;
}

/// A friend in a group being edited: an existing friend, or a new one made
/// when the group is saved (a typed name or a phone contact).
class MemberDraft {
  const MemberDraft.existing(String this.personId, this.name, {this.phone}) : newName = false;
  const MemberDraft.newFriend(this.name, {this.phone})
      : personId = null,
        newName = true;

  final String? personId;
  final String name;
  final String? phone;
  final bool newName;
}

/// A group with its members, for the edit screen.
class GroupDetail {
  const GroupDetail({required this.row, required this.members});

  final GroupRow row;
  final List<Friend> members;
}

/// One person's numbers inside a group (screen 7 "Members").
class GroupMemberLine {
  const GroupMemberLine({
    required this.personId,
    required this.name,
    required this.billed,
    required this.bills,
    required this.paidBack,
    required this.net,
  });

  final String personId;
  final String name;

  /// Their shares across this group's bills.
  final Money billed;
  final int bills;

  /// What they paid back through this group's settlements.
  final Money paidBack;

  /// Plus: they owe the user in this group.
  final Money net;
}

/// One of the group's bills (screen 7 "Bills").
class GroupBillLine {
  const GroupBillLine({required this.row, required this.total, required this.people});

  final BillRow row;
  final Money total;
  final int people;

  String get title => row.note.isEmpty ? 'Bill' : row.note;
  DateTime get date => LdDates.fromDb(row.date);
}

/// Everything Group detail shows, from this group's bills and settlements only.
class GroupView {
  const GroupView({
    required this.row,
    required this.memberCount,
    required this.members,
    required this.bills,
    required this.settlements,
  });

  final GroupRow row;

  /// Friends saved in the group (the user is in too).
  final int memberCount;
  final List<GroupMemberLine> members;
  final List<GroupBillLine> bills;
  final List<EntryItem> settlements;

  int get people => memberCount + 1;
  Money get totalSpent => bills.fold(Money.zero, (a, b) => a + b.total);
  Money get yourShare =>
      bills.fold(Money.zero, (a, b) => a + Money(b.row.userIncluded ? b.row.userSharePaise : 0));
  Money get paidBack => members.fold(Money.zero, (a, m) => a + m.paidBack);
  Money get net => members.fold(Money.zero, (a, m) => a + m.net);
}

/// Saved groups (PRD Feature 3): a shortcut for who is usually in a bill.
class GroupsRepository {
  GroupsRepository(this.db, this.people, {DateTime Function()? clock, String Function()? newId})
      : _clock = clock ?? DateTime.now,
        _newId = newId ?? const Uuid().v4;

  final AppDatabase db;
  final LendenRepository people;
  final DateTime Function() _clock;
  final String Function() _newId;

  static const int maxName = 40;

  /// Every group A to Z with members, last bill and what the user gets from
  /// it (TRD "Group ka hisaab").
  Stream<List<GroupSummary>> watchGroups() {
    return db
        .customSelect(
          '''
SELECT g.id, g.name, g.icon_kind, g.icon_value,
  (SELECT COUNT(*) FROM group_members m WHERE m.group_id = g.id) AS members,
  (SELECT MAX(b.date) FROM bills b WHERE b.group_id = g.id) AS last_bill,
  (SELECT COALESCE(SUM(CASE e.type WHEN 'gave' THEN e.amount_paise ELSE -e.amount_paise END), 0)
     FROM entries e LEFT JOIN bills b ON b.id = e.bill_id
     WHERE b.group_id = g.id OR e.group_id = g.id) AS net
FROM "groups" g
ORDER BY g.name COLLATE NOCASE''',
          readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
            db.groups,
            db.groupMembers,
            db.bills,
            db.entries,
          },
        )
        .watch()
        .map((rows) => <GroupSummary>[
              for (final r in rows)
                GroupSummary(
                  id: r.read<String>('id'),
                  name: r.read<String>('name'),
                  iconKind: r.read<String>('icon_kind'),
                  iconValue: r.read<String>('icon_value'),
                  memberCount: r.read<int>('members'),
                  net: Money(r.read<int>('net')),
                  lastBill: r.readNullable<String>('last_bill') == null
                      ? null
                      : LdDates.fromDb(r.read<String>('last_bill')),
                ),
            ]);
  }

  Future<GroupDetail?> group(String id) async {
    final row = await (db.select(db.groups)..where((g) => g.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final ids = await (db.select(db.groupMembers)..where((m) => m.groupId.equals(id))).map((m) => m.personId).get();
    final members = <Friend>[];
    for (final pid in ids) {
      final f = await people.friend(pid);
      if (f != null) members.add(f);
    }
    members.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return GroupDetail(row: row, members: members);
  }

  Future<GroupRow?> groupByName(String name) => (db.select(db.groups)
        ..where((g) => g.name.collate(Collate.noCase).equals(LendenRepository.cleanName(name))))
      .getSingleOrNull();

  /// Adds ([id] null) or changes a group, making new friends as needed, and
  /// sets its members to exactly [members]. Throws [DuplicateNameError] if
  /// another group has the name. Returns the group id.
  Future<String> saveGroup({
    String? id,
    required String name,
    required String iconKind,
    required String iconValue,
    required List<MemberDraft> members,
  }) {
    return db.transaction(() async {
      final clean = LendenRepository.cleanName(name);
      final same = await groupByName(clean);
      if (same != null && same.id != id) throw DuplicateNameError(clean);
      final now = _clock().millisecondsSinceEpoch;
      final gid = id ?? _newId();
      if (id == null) {
        await db.into(db.groups).insert(GroupsCompanion.insert(
              id: gid,
              name: clean,
              iconKind: iconKind,
              iconValue: iconValue,
              createdAt: now,
              updatedAt: now,
            ));
      } else {
        await (db.update(db.groups)..where((g) => g.id.equals(id))).write(GroupsCompanion(
          name: Value(clean),
          iconKind: Value(iconKind),
          iconValue: Value(iconValue),
          updatedAt: Value(now),
        ));
      }
      final ids = <String>{
        for (final m in members) m.personId ?? await people.personFor(m.name, phone: m.phone),
      };
      await (db.delete(db.groupMembers)..where((m) => m.groupId.equals(gid))).go();
      for (final pid in ids) {
        await db.into(db.groupMembers).insert(GroupMembersCompanion.insert(groupId: gid, personId: pid));
      }
      return gid;
    });
  }

  /// A group's own numbers, live: any change to its tables reloads it.
  /// Null once the group is gone.
  Stream<GroupView?> watchGroupView(String id) {
    return db
        .customSelect('SELECT 1', readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
          db.groups,
          db.groupMembers,
          db.bills,
          db.entries,
          db.persons,
        })
        .watch()
        .asyncMap((_) => groupView(id));
  }

  Future<GroupView?> groupView(String id) async {
    final row = await (db.select(db.groups)..where((g) => g.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final memberIds =
        await (db.select(db.groupMembers)..where((m) => m.groupId.equals(id))).map((m) => m.personId).get();

    final bills = await db.customSelect(
      '''
SELECT b.*,
  (SELECT COUNT(*) FROM entries e WHERE e.bill_id = b.id) AS friends,
  (SELECT COALESCE(SUM(e.amount_paise), 0) FROM entries e WHERE e.bill_id = b.id) AS shares
FROM bills b WHERE b.group_id = ?1
ORDER BY b.date DESC, b.created_at DESC''',
      variables: <Variable<Object>>[Variable<String>(id)],
      readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{db.bills, db.entries},
    ).get();

    final lines = await db.customSelect(
      '''
SELECT e.person_id AS pid, p.name AS name,
  COALESCE(SUM(CASE WHEN e.bill_id IS NOT NULL THEN e.amount_paise ELSE 0 END), 0) AS billed,
  COUNT(DISTINCT e.bill_id) AS bills,
  COALESCE(SUM(CASE WHEN e.is_settlement = 1 AND e.type = 'took' THEN e.amount_paise ELSE 0 END), 0) AS paid_back,
  COALESCE(SUM(CASE e.type WHEN 'gave' THEN e.amount_paise ELSE -e.amount_paise END), 0) AS net
FROM entries e
JOIN persons p ON p.id = e.person_id
LEFT JOIN bills b ON b.id = e.bill_id
WHERE b.group_id = ?1 OR e.group_id = ?1
GROUP BY e.person_id''',
      variables: <Variable<Object>>[Variable<String>(id)],
      readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{db.entries, db.persons, db.bills},
    ).get();

    final byId = <String, GroupMemberLine>{
      for (final r in lines)
        r.read<String>('pid'): GroupMemberLine(
          personId: r.read<String>('pid'),
          name: r.read<String>('name'),
          billed: Money(r.read<int>('billed')),
          bills: r.read<int>('bills'),
          paidBack: Money(r.read<int>('paid_back')),
          net: Money(r.read<int>('net')),
        ),
    };
    // Saved members with nothing yet show too, at 0.
    for (final pid in memberIds) {
      if (byId.containsKey(pid)) continue;
      final f = await people.friend(pid);
      if (f != null) {
        byId[pid] = GroupMemberLine(
          personId: pid,
          name: f.name,
          billed: Money.zero,
          bills: 0,
          paidBack: Money.zero,
          net: Money.zero,
        );
      }
    }
    final members = byId.values.toList()
      ..sort((a, b) {
        final c = b.net.paise.compareTo(a.net.paise);
        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    final settleQ = db.select(db.entries).join(<Join<HasResultSet, dynamic>>[
      innerJoin(db.persons, db.persons.id.equalsExp(db.entries.personId)),
    ])
      ..where(db.entries.groupId.equals(id) & db.entries.isSettlement.equals(true))
      ..orderBy(<OrderingTerm>[OrderingTerm.desc(db.entries.date), OrderingTerm.desc(db.entries.createdAt)]);
    final settlements = <EntryItem>[
      for (final r in await settleQ.get())
        EntryItem(row: r.readTable(db.entries), personName: r.readTable(db.persons).name),
    ];

    return GroupView(
      row: row,
      memberCount: memberIds.length,
      members: members,
      settlements: settlements,
      bills: <GroupBillLine>[
        for (final r in bills)
          () {
            final b = db.bills.map(r.data);
            final friends = r.read<int>('friends');
            return GroupBillLine(
              row: b,
              total: Money((b.userIncluded ? b.userSharePaise : 0) + r.read<int>('shares')),
              people: friends + (b.userIncluded ? 1 : 0),
            );
          }(),
      ],
    );
  }

  /// Deletes a group. Its bills stay in each friend's ledger (the bills
  /// just lose their group).
  Future<void> deleteGroup(String id) => (db.delete(db.groups)..where((g) => g.id.equals(id))).go();
}
