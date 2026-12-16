import 'package:csv/csv.dart';

import '../../../core/db/database.dart';
import '../../../core/money/money.dart';

/// LenDen's backup file (TRD "CSV format (v1)"): one UTF-8 CSV with a BOM,
/// a header row, then `meta`, `person`, `group`, `group_member`, `bill` and
/// `entry` rows. Amounts are in units ("200.00"), parsed to paise.
///
/// The last four columns (title, phone, icon_kind, icon_value) came after
/// the TRD draft; files without them still read.
abstract final class BackupCsv {
  static const String version = 'lenden-csv-v1';

  static const List<String> header = <String>[
    'record_type', 'id', 'name', 'person_id', 'person_name', 'type', 'amount', 'date', 'note', //
    'is_settlement', 'bill_id', 'share_locked', 'group_id', 'user_included', 'user_share',
    'user_share_locked', 'created_at', 'updated_at', 'title', 'phone', 'icon_kind', 'icon_value',
  ];

  /// "lenden-backup-2026-12-16.csv".
  static String fileName(DateTime day) =>
      'lenden-backup-${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}.csv';

  static String _amount(int paise) {
    final m = Money(paise);
    return '${m.isNegative ? '-' : ''}${m.unitsPart}.${m.paisePart.toString().padLeft(2, '0')}';
  }

  static String _bool(bool b) => b ? '1' : '0';

  /// The whole backup as CSV text (with the BOM).
  static String encode(BackupData d, {required int exportedAt}) {
    List<String> row(Map<String, Object?> v) => <String>[for (final h in header) '${v[h] ?? ''}'];
    final rows = <List<String>>[
      header,
      row(<String, Object?>{'record_type': 'meta', 'id': version, 'created_at': exportedAt}),
      for (final p in d.persons)
        row(<String, Object?>{
          'record_type': 'person',
          'id': p.id,
          'name': p.name,
          'phone': p.phone,
          'created_at': p.createdAt,
          'updated_at': p.updatedAt,
        }),
      for (final g in d.groups)
        row(<String, Object?>{
          'record_type': 'group',
          'id': g.id,
          'name': g.name,
          'icon_kind': g.iconKind,
          'icon_value': g.iconValue,
          'created_at': g.createdAt,
          'updated_at': g.updatedAt,
        }),
      for (final m in d.members)
        row(<String, Object?>{'record_type': 'group_member', 'person_id': m.personId, 'group_id': m.groupId}),
      for (final b in d.bills)
        row(<String, Object?>{
          'record_type': 'bill',
          'id': b.id,
          'date': b.date,
          'note': b.note,
          'group_id': b.groupId,
          'user_included': _bool(b.userIncluded),
          'user_share': _amount(b.userSharePaise),
          'user_share_locked': _bool(b.userShareLocked),
          'created_at': b.createdAt,
          'updated_at': b.updatedAt,
        }),
      for (final e in d.entries)
        row(<String, Object?>{
          'record_type': 'entry',
          'id': e.id,
          'person_id': e.personId,
          'person_name': d.personName(e.personId),
          'type': e.type,
          'amount': _amount(e.amountPaise),
          'date': e.date,
          'note': e.note,
          'title': e.title,
          'is_settlement': _bool(e.isSettlement),
          'bill_id': e.billId,
          'share_locked': _bool(e.shareLocked),
          'group_id': e.groupId,
          'created_at': e.createdAt,
          'updated_at': e.updatedAt,
        }),
    ];
    return Csv(addBom: true, autoDetect: false).encode(rows);
  }

  /// Reads a backup (or a hand-made CSV of entries). Every problem is
  /// collected with its line number; [ParsedBackup.errors] empty means good.
  static ParsedBackup decode(String text) {
    final clean = text.startsWith('﻿') ? text.substring(1) : text;
    final List<List<dynamic>> raw;
    try {
      raw = Csv(autoDetect: false).decode(clean);
    } on Object {
      return const ParsedBackup.failed(<BackupError>[BackupError(1, "This isn't a CSV file LenDen can read.")]);
    }
    if (raw.isEmpty) return const ParsedBackup.failed(<BackupError>[BackupError(1, 'The file is empty.')]);

    // Columns by the header's names (any order); without a header, the v1 order.
    var cols = <String, int>{for (var i = 0; i < header.length; i++) header[i]: i};
    var start = 0;
    final first = raw.first.map((c) => '$c'.trim().toLowerCase()).toList();
    if (first.isNotEmpty && first.first == 'record_type') {
      cols = <String, int>{for (var i = 0; i < first.length; i++) first[i]: i};
      start = 1;
    }
    String cell(List<dynamic> r, String name) {
      final i = cols[name];
      return i == null || i >= r.length ? '' : '${r[i]}'.trim();
    }

    final out = _Builder();
    var hasMeta = false;
    for (var i = start; i < raw.length; i++) {
      final r = raw[i];
      final line = i + 1;
      final kind = cell(r, 'record_type').toLowerCase();
      if (kind.isEmpty && r.every((c) => '$c'.trim().isEmpty)) continue;
      switch (kind) {
        case 'meta':
          hasMeta = true;
          if (cell(r, 'id') != version) out.error(line, 'This file is from another version (${cell(r, 'id')}).');
        case 'person':
          out.person(line, cell(r, 'id'), cell(r, 'name'), cell(r, 'phone'), cell(r, 'created_at'), cell(r, 'updated_at'));
        case 'group':
          out.group(line, cell(r, 'id'), cell(r, 'name'), cell(r, 'icon_kind'), cell(r, 'icon_value'),
              cell(r, 'created_at'), cell(r, 'updated_at'));
        case 'group_member':
          out.member(line, cell(r, 'group_id'), cell(r, 'person_id'));
        case 'bill':
          out.bill(line, <String, String>{for (final h in cols.keys) h: cell(r, h)});
        case 'entry':
          out.entry(line, <String, String>{for (final h in cols.keys) h: cell(r, h)});
        default:
          out.error(line, 'Unknown row type "${cell(r, 'record_type')}".');
      }
    }
    final handMade = !hasMeta && start == 1 && out.entries.isNotEmpty && out.bills.isEmpty && out.groups.isEmpty;
    if (!hasMeta && !handMade) {
      out.errors.insert(0, const BackupError(1, "This isn't a LenDen backup. Export one from Settings › Export CSV."));
    }
    out.checkLinks();
    return out.build();
  }
}

/// One problem in the file, by line.
class BackupError {
  const BackupError(this.line, this.message);
  final int line;
  final String message;

  @override
  String toString() => 'Line $line: $message';
}

/// Everything in the app, for export (or read from a backup).
class BackupData {
  const BackupData({
    required this.persons,
    required this.groups,
    required this.members,
    required this.bills,
    required this.entries,
  });

  final List<PersonRow> persons;
  final List<GroupRow> groups;
  final List<GroupMemberRow> members;
  final List<BillRow> bills;
  final List<EntryRow> entries;

  String personName(String id) => persons.firstWhere((p) => p.id == id, orElse: () => _unknown).name;

  static const PersonRow _unknown = PersonRow(id: '', name: '', createdAt: 0, updatedAt: 0);
}

/// An entry from a file. [id] or [personId] may be empty in a hand-made CSV;
/// then [personName] says who it is with.
class FileEntry {
  const FileEntry({required this.line, required this.row, required this.personName});

  final int line;

  /// The entry as it would be stored; empty id and person id when unknown.
  final EntryRow row;
  final String personName;
}

/// What [BackupCsv.decode] read.
class ParsedBackup {
  const ParsedBackup({
    required this.persons,
    required this.groups,
    required this.members,
    required this.bills,
    required this.entries,
    required this.errors,
  });

  const ParsedBackup.failed(this.errors)
      : persons = const <PersonRow>[],
        groups = const <GroupRow>[],
        members = const <GroupMemberRow>[],
        bills = const <BillRow>[],
        entries = const <FileEntry>[];

  final List<PersonRow> persons;
  final List<GroupRow> groups;
  final List<GroupMemberRow> members;
  final List<BillRow> bills;
  final List<FileEntry> entries;
  final List<BackupError> errors;

  bool get ok => errors.isEmpty;
}

class _Builder {
  final persons = <PersonRow>[];
  final groups = <GroupRow>[];
  final members = <GroupMemberRow>[];
  final bills = <BillRow>[];
  final entries = <FileEntry>[];
  final errors = <BackupError>[];

  void error(int line, String message) => errors.add(BackupError(line, message));

  int? _time(int line, String s, {required bool needed}) {
    if (s.isEmpty) return needed ? 0 : null;
    final v = int.tryParse(s);
    if (v == null) error(line, 'Time "$s" is not a number.');
    return v;
  }

  static final RegExp _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  bool _date(int line, String s) {
    if (!_day.hasMatch(s)) {
      error(line, 'Date "$s" should look like 2026-12-14.');
      return false;
    }
    final p = s.split('-').map(int.parse).toList();
    final d = DateTime(p[0], p[1], p[2]);
    if (d.month != p[1] || d.day != p[2]) {
      error(line, 'Date "$s" does not exist.');
      return false;
    }
    return true;
  }

  int? _money(int line, String s, {bool allowZero = false}) {
    final r = allowZero ? Money.parse(s) : Money.parseEntry(s);
    if (r.value == null) {
      error(line, 'Amount "$s" is not valid.');
      return null;
    }
    return r.value!.paise;
  }

  bool? _flag(int line, String s, String what) {
    if (s.isEmpty || s == '0' || s.toLowerCase() == 'false') return false;
    if (s == '1' || s.toLowerCase() == 'true') return true;
    error(line, '$what should be 0 or 1, not "$s".');
    return null;
  }

  void person(int line, String id, String name, String phone, String created, String updated) {
    if (name.isEmpty) return error(line, 'A friend needs a name.');
    if (name.length > 40) return error(line, 'The name "$name" is longer than 40 letters.');
    final c = _time(line, created, needed: true), u = _time(line, updated, needed: true);
    persons.add(PersonRow(
      id: id,
      name: name.replaceAll(RegExp(r'\s+'), ' '),
      phone: phone.isEmpty ? null : phone,
      createdAt: c ?? 0,
      updatedAt: u ?? c ?? 0,
    ));
  }

  void group(int line, String id, String name, String kind, String value, String created, String updated) {
    if (name.isEmpty) return error(line, 'A group needs a name.');
    final k = kind.isEmpty ? 'emoji' : kind;
    if (k != 'emoji' && k != 'symbol') return error(line, 'Group icon type "$kind" should be emoji or symbol.');
    final c = _time(line, created, needed: true), u = _time(line, updated, needed: true);
    groups.add(GroupRow(
      id: id,
      name: name,
      iconKind: k,
      iconValue: value.isEmpty ? (k == 'emoji' ? '👥' : 'group') : value,
      createdAt: c ?? 0,
      updatedAt: u ?? c ?? 0,
    ));
  }

  void member(int line, String groupId, String personId) {
    if (groupId.isEmpty || personId.isEmpty) return error(line, 'A group member needs group_id and person_id.');
    members.add(GroupMemberRow(groupId: groupId, personId: personId));
  }

  void bill(int line, Map<String, String> v) {
    final ok = _date(line, v['date'] ?? '');
    final share = _money(line, v['user_share'] ?? '0', allowZero: true);
    final inc = _flag(line, v['user_included'] ?? '', 'user_included');
    final locked = _flag(line, v['user_share_locked'] ?? '', 'user_share_locked');
    final c = _time(line, v['created_at'] ?? '', needed: true), u = _time(line, v['updated_at'] ?? '', needed: true);
    if ((v['id'] ?? '').isEmpty) return error(line, 'A bill needs its id.');
    if (!ok || share == null || inc == null || locked == null) return;
    bills.add(BillRow(
      id: v['id']!,
      note: v['note'] ?? '',
      date: v['date']!,
      userIncluded: inc,
      userSharePaise: share,
      userShareLocked: locked,
      groupId: (v['group_id'] ?? '').isEmpty ? null : v['group_id'],
      createdAt: c ?? 0,
      updatedAt: u ?? c ?? 0,
    ));
  }

  void entry(int line, Map<String, String> v) {
    final type = (v['type'] ?? '').toLowerCase();
    if (type != 'gave' && type != 'took') error(line, 'Type should be gave or took, not "${v['type']}".');
    final amount = _money(line, v['amount'] ?? '');
    final ok = _date(line, v['date'] ?? '');
    final settle = _flag(line, v['is_settlement'] ?? '', 'is_settlement');
    final locked = _flag(line, v['share_locked'] ?? '', 'share_locked');
    final personId = v['person_id'] ?? '';
    final personName = (v['person_name'] ?? '').replaceAll(RegExp(r'\s+'), ' ');
    if (personId.isEmpty && personName.isEmpty) error(line, 'An entry needs person_name (or person_id).');
    final c = _time(line, v['created_at'] ?? '', needed: false), u = _time(line, v['updated_at'] ?? '', needed: false);
    String? opt(String k) => (v[k] ?? '').isEmpty ? null : v[k];
    if (amount == null || !ok || settle == null || locked == null || (type != 'gave' && type != 'took')) return;
    if (personId.isEmpty && personName.isEmpty) return;
    entries.add(FileEntry(
      line: line,
      personName: personName,
      row: EntryRow(
        id: v['id'] ?? '',
        personId: personId,
        type: type,
        amountPaise: amount,
        date: v['date']!,
        title: opt('title'),
        note: opt('note'),
        isSettlement: settle,
        billId: opt('bill_id'),
        shareLocked: locked,
        groupId: opt('group_id'),
        createdAt: c ?? 0,
        updatedAt: u ?? c ?? 0,
      ),
    ));
  }

  /// References inside the file: bills, groups and friends that rows name.
  void checkLinks() {
    final personIds = {for (final p in persons) p.id};
    final groupIds = {for (final g in groups) g.id};
    final billIds = {for (final b in bills) b.id};
    for (final m in members) {
      if (!personIds.contains(m.personId) || !groupIds.contains(m.groupId)) {
        error(0, 'A group member points to a friend or group that is not in the file.');
        break;
      }
    }
    for (final e in entries) {
      final r = e.row;
      if (r.billId != null && !billIds.contains(r.billId)) error(e.line, 'This entry names a bill that is not in the file.');
      if (r.personId.isNotEmpty && !personIds.contains(r.personId) && e.personName.isEmpty) {
        error(e.line, 'This entry names a friend that is not in the file.');
      }
    }
  }

  ParsedBackup build() => ParsedBackup(
        persons: persons,
        groups: groups,
        members: members,
        bills: bills,
        entries: entries,
        errors: errors,
      );
}
