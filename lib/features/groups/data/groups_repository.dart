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

  /// Deletes a group. Its bills stay in each friend's ledger (the bills
  /// just lose their group).
  Future<void> deleteGroup(String id) => (db.delete(db.groups)..where((g) => g.id.equals(id))).go();
}
