import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/database.dart';
import '../../lenden/data/lenden_repository.dart';
import 'backup_csv.dart';

/// How a row from the file compares with the app (PRD "CSV import, Merge").
enum ImportStatus {
  /// Same id, same data: skipped.
  same,

  /// Same id, different data: the user picks which to keep.
  changed,

  /// Not in the app: added.
  added,

  /// No id (hand-made), and the app already has the same friend, day and
  /// amount: added unless the user unticks it.
  maybeDuplicate,
}

class PlannedEntry {
  const PlannedEntry({required this.file, required this.personId, required this.status, this.existing});

  final FileEntry file;

  /// The app's id for the friend (an existing one, or the one made on import).
  final String personId;
  final ImportStatus status;
  final EntryRow? existing;
}

class PlannedBill {
  const PlannedBill({required this.file, required this.status, this.existing});

  final BillRow file;
  final ImportStatus status;
  final BillRow? existing;
}

/// What a Merge would do, shown on the preview before anything is written.
class ImportPlan {
  const ImportPlan({
    required this.backup,
    required this.newPersons,
    required this.personIds,
    required this.groupIds,
    required this.newGroups,
    required this.bills,
    required this.entries,
  });

  final ParsedBackup backup;

  /// Friends to add, keyed by the id they will get.
  final Map<String, PersonRow> newPersons;

  /// File person id (or `name:` + the lower-case name) → app person id.
  final Map<String, String> personIds;

  /// File group id → app group id.
  final Map<String, String> groupIds;
  final List<GroupRow> newGroups;
  final List<PlannedBill> bills;
  final List<PlannedEntry> entries;

  int count(ImportStatus s) => entries.where((e) => e.status == s).length;
  List<PlannedEntry> get changed => entries.where((e) => e.status == ImportStatus.changed).toList();
  List<PlannedEntry> get maybeDuplicates => entries.where((e) => e.status == ImportStatus.maybeDuplicate).toList();
}

/// What an import did.
class ImportSummary {
  const ImportSummary({required this.added, required this.skipped, required this.changed, required this.friends});

  final int added;
  final int skipped;
  final int changed;

  /// New friends made.
  final int friends;
}

/// Backup and restore through the CSV file (TRD "CSV aur PDF").
class BackupRepository {
  BackupRepository(this.db, {DateTime Function()? clock, String Function()? newId})
      : _clock = clock ?? DateTime.now,
        _newId = newId ?? const Uuid().v4;

  final AppDatabase db;
  final DateTime Function() _clock;
  final String Function() _newId;

  Future<BackupData> readAll() async => BackupData(
        persons: await (db.select(db.persons)..orderBy(<OrderingTerm Function($PersonsTable)>[(p) => OrderingTerm.asc(p.createdAt)])).get(),
        groups: await db.select(db.groups).get(),
        members: await db.select(db.groupMembers).get(),
        bills: await (db.select(db.bills)..orderBy(<OrderingTerm Function($BillsTable)>[(b) => OrderingTerm.asc(b.createdAt)])).get(),
        entries: await (db.select(db.entries)..orderBy(<OrderingTerm Function($EntriesTable)>[(e) => OrderingTerm.asc(e.createdAt)])).get(),
      );

  /// The whole app as CSV text.
  Future<String> exportCsv() async =>
      BackupCsv.encode(await readAll(), exportedAt: _clock().millisecondsSinceEpoch);

  static String _nameKey(String name) => 'name:${LendenRepository.cleanName(name).toLowerCase()}';

  /// Works out a Merge without writing anything.
  Future<ImportPlan> plan(ParsedBackup b) async {
    final appPersons = await db.select(db.persons).get();
    final byId = {for (final p in appPersons) p.id: p};
    final byName = {for (final p in appPersons) p.name.toLowerCase(): p};
    final now = _clock().millisecondsSinceEpoch;

    final personIds = <String, String>{};
    final newPersons = <String, PersonRow>{};
    String resolve({required String fileId, required String name, String? phone, int? created, int? updated}) {
      if (fileId.isNotEmpty && personIds.containsKey(fileId)) return personIds[fileId]!;
      final key = _nameKey(name);
      if (fileId.isEmpty && personIds.containsKey(key)) return personIds[key]!;
      String id;
      if (fileId.isNotEmpty && byId.containsKey(fileId)) {
        id = fileId;
      } else if (byName.containsKey(LendenRepository.cleanName(name).toLowerCase())) {
        id = byName[LendenRepository.cleanName(name).toLowerCase()]!.id;
      } else {
        final existingNew = newPersons.values.where((p) => p.name.toLowerCase() == LendenRepository.cleanName(name).toLowerCase());
        if (existingNew.isNotEmpty) {
          id = existingNew.first.id;
        } else {
          id = fileId.isNotEmpty ? fileId : _newId();
          newPersons[id] = PersonRow(
            id: id,
            name: LendenRepository.cleanName(name),
            phone: phone,
            phoneKey: phone == null ? null : LendenRepository.phoneKey(phone),
            createdAt: created ?? now,
            updatedAt: updated ?? now,
          );
        }
      }
      if (fileId.isNotEmpty) personIds[fileId] = id;
      personIds[key] = id;
      return id;
    }

    for (final p in b.persons) {
      resolve(fileId: p.id, name: p.name, phone: p.phone, created: p.createdAt, updated: p.updatedAt);
    }

    final appGroups = await db.select(db.groups).get();
    final groupIds = <String, String>{};
    final newGroups = <GroupRow>[];
    for (final g in b.groups) {
      final sameId = appGroups.where((a) => a.id == g.id);
      final sameName = appGroups.where((a) => a.name.toLowerCase() == g.name.toLowerCase());
      if (sameId.isNotEmpty) {
        groupIds[g.id] = g.id;
      } else if (sameName.isNotEmpty) {
        groupIds[g.id] = sameName.first.id;
      } else {
        final id = g.id.isEmpty ? _newId() : g.id;
        groupIds[g.id] = id;
        newGroups.add(g.copyWith(id: id));
      }
    }

    final appBills = {for (final x in await db.select(db.bills).get()) x.id: x};
    final bills = <PlannedBill>[];
    for (final fb in b.bills) {
      final mapped = fb.copyWith(groupId: Value(fb.groupId == null ? null : groupIds[fb.groupId] ?? fb.groupId));
      final old = appBills[fb.id];
      bills.add(PlannedBill(
        file: mapped,
        existing: old,
        status: old == null ? ImportStatus.added : (_sameBill(old, mapped) ? ImportStatus.same : ImportStatus.changed),
      ));
    }

    final appEntries = await db.select(db.entries).get();
    final entryById = {for (final e in appEntries) e.id: e};
    final entries = <PlannedEntry>[];
    for (final fe in b.entries) {
      final fileName = fe.personName.isNotEmpty
          ? fe.personName
          : b.persons.firstWhere((p) => p.id == fe.row.personId, orElse: () => const PersonRow(id: '', name: '?', createdAt: 0, updatedAt: 0)).name;
      final pid = resolve(fileId: fe.row.personId, name: fileName);
      final mapped = fe.row.copyWith(
        personId: pid,
        groupId: Value(fe.row.groupId == null ? null : groupIds[fe.row.groupId] ?? fe.row.groupId),
      );
      final file = FileEntry(line: fe.line, personName: fileName, row: mapped);
      if (fe.row.id.isEmpty) {
        final dup = appEntries.any((e) => e.personId == pid && e.date == mapped.date && e.amountPaise == mapped.amountPaise);
        entries.add(PlannedEntry(file: file, personId: pid, status: dup ? ImportStatus.maybeDuplicate : ImportStatus.added));
        continue;
      }
      final old = entryById[fe.row.id];
      entries.add(PlannedEntry(
        file: file,
        personId: pid,
        existing: old,
        status: old == null ? ImportStatus.added : (_sameEntry(old, mapped) ? ImportStatus.same : ImportStatus.changed),
      ));
    }

    return ImportPlan(
      backup: b,
      newPersons: newPersons,
      personIds: personIds,
      groupIds: groupIds,
      newGroups: newGroups,
      bills: bills,
      entries: entries,
    );
  }

  static bool _sameBill(BillRow a, BillRow b) =>
      a.note == b.note &&
      a.date == b.date &&
      a.userIncluded == b.userIncluded &&
      a.userSharePaise == b.userSharePaise &&
      a.userShareLocked == b.userShareLocked &&
      a.groupId == b.groupId;

  static bool _sameEntry(EntryRow a, EntryRow b) =>
      a.personId == b.personId &&
      a.type == b.type &&
      a.amountPaise == b.amountPaise &&
      a.date == b.date &&
      a.title == b.title &&
      a.note == b.note &&
      a.isSettlement == b.isSettlement &&
      a.billId == b.billId &&
      a.shareLocked == b.shareLocked &&
      a.groupId == b.groupId;

  /// Applies a Merge in one transaction. [useFile] holds the changed rows
  /// (by line) where the file's version wins; [skip] the "maybe duplicate"
  /// rows the user unticked.
  Future<ImportSummary> merge(ImportPlan plan, {Set<int> useFile = const <int>{}, Set<int> skip = const <int>{}}) {
    return db.transaction(() async {
      for (final p in plan.newPersons.values) {
        await db.into(db.persons).insert(p);
      }
      for (final g in plan.newGroups) {
        await db.into(db.groups).insert(g);
      }
      for (final m in plan.backup.members) {
        final pid = plan.personIds[m.personId];
        final gid = plan.groupIds[m.groupId];
        if (pid == null || gid == null) continue;
        await db.into(db.groupMembers).insert(
              GroupMembersCompanion.insert(groupId: gid, personId: pid),
              mode: InsertMode.insertOrIgnore,
            );
      }
      for (final b in plan.bills) {
        if (b.status == ImportStatus.added) await db.into(db.bills).insert(b.file);
        if (b.status == ImportStatus.changed) await db.into(db.bills).insertOnConflictUpdate(b.file);
      }
      var added = 0, skipped = 0, changed = 0;
      final now = _clock().millisecondsSinceEpoch;
      for (final e in plan.entries) {
        final row = e.file.row;
        switch (e.status) {
          case ImportStatus.same:
            skipped++;
          case ImportStatus.changed:
            if (useFile.contains(e.file.line)) {
              await db.into(db.entries).insertOnConflictUpdate(row);
              changed++;
            } else {
              skipped++;
            }
          case ImportStatus.maybeDuplicate when skip.contains(e.file.line):
            skipped++;
          case ImportStatus.added || ImportStatus.maybeDuplicate:
            await db.into(db.entries).insert(row.copyWith(
                  id: row.id.isEmpty ? _newId() : row.id,
                  createdAt: row.createdAt == 0 ? now : row.createdAt,
                  updatedAt: row.updatedAt == 0 ? now : row.updatedAt,
                ));
            added++;
        }
      }
      return ImportSummary(added: added, skipped: skipped, changed: changed, friends: plan.newPersons.length);
    });
  }

  /// Replace all: empties every table, then writes the file's data, in one
  /// transaction (all or nothing).
  Future<ImportSummary> replaceAll(ParsedBackup b) {
    return db.transaction(() async {
      await db.delete(db.entries).go();
      await db.delete(db.bills).go();
      await db.delete(db.groupMembers).go();
      await db.delete(db.groups).go();
      await db.delete(db.persons).go();
      final plan = await this.plan(b);
      final s = await merge(plan);
      return s;
    });
  }
}
