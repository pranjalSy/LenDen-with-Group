// Drift's check() refers to its own column; that is how the API works.
// ignore_for_file: recursive_getters

import 'package:drift/drift.dart';

/// Tables from the TRD, schemaVersion 1.
///
/// All ids are UUID v4 text, all times are Unix milliseconds UTC, all amounts
/// are paise. Dates are 'YYYY-MM-DD' in the phone's local day.

@DataClassName('PersonRow')
class Persons extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 40).customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();
  TextColumn get phone => text().nullable()();

  /// Last 10 digits of [phone], to recognise the same friend.
  TextColumn get phoneKey => text().named('phone_key').nullable()();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('GroupRow')
class Groups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();

  /// 'emoji' or 'symbol'.
  TextColumn get iconKind => text().named('icon_kind').check(iconKind.isIn(<String>['emoji', 'symbol']))();

  /// The emoji itself, or a Material Symbol name.
  TextColumn get iconValue => text().named('icon_value')();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('GroupMemberRow')
class GroupMembers extends Table {
  TextColumn get groupId => text().named('group_id').references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get personId => text().named('person_id').references(Persons, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{groupId, personId};
}

/// A split bill. Its total is never stored: user_share + the sum of its entries.
@DataClassName('BillRow')
class Bills extends Table {
  TextColumn get id => text()();
  TextColumn get note => text().withLength(max: 100)();
  TextColumn get date => text()();
  BoolColumn get userIncluded => boolean().named('user_included')();
  IntColumn get userSharePaise => integer().named('user_share_paise').check(userSharePaise.isBiggerOrEqualValue(0))();
  BoolColumn get userShareLocked => boolean().named('user_share_locked').withDefault(const Constant(false))();
  TextColumn get groupId =>
      text().named('group_id').nullable().references(Groups, #id, onDelete: KeyAction.setNull)();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('EntryRow')
@TableIndex(name: 'entries_person_date', columns: <Symbol>{#personId, #date})
@TableIndex(name: 'entries_bill', columns: <Symbol>{#billId})
@TableIndex(name: 'entries_created', columns: <Symbol>{#createdAt})
class Entries extends Table {
  TextColumn get id => text()();
  TextColumn get personId => text().named('person_id').references(Persons, #id, onDelete: KeyAction.cascade)();

  /// 'gave' (friend owes the user) or 'took' (user owes the friend).
  TextColumn get type => text().check(type.isIn(<String>['gave', 'took']))();
  IntColumn get amountPaise => integer().named('amount_paise').check(amountPaise.isBiggerThanValue(0))();
  TextColumn get date => text()();
  TextColumn get title => text().withLength(max: 60).nullable()();
  TextColumn get note => text().withLength(max: 100).nullable()();
  BoolColumn get isSettlement => boolean().named('is_settlement').withDefault(const Constant(false))();
  TextColumn get billId => text().named('bill_id').nullable().references(Bills, #id, onDelete: KeyAction.cascade)();
  BoolColumn get shareLocked => boolean().named('share_locked').withDefault(const Constant(false))();

  /// Only for a settlement made from a group screen.
  TextColumn get groupId =>
      text().named('group_id').nullable().references(Groups, #id, onDelete: KeyAction.setNull)();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<String> get customConstraints => <String>['UNIQUE (bill_id, person_id)'];
}

/// Plain preferences. Secrets (PIN hash, DB key) never live here.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}
