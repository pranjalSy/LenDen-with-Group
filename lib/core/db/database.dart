import 'package:drift/drift.dart';

import '../money/money.dart';
import 'tables.dart';

part 'database.g.dart';

/// The LenDen database (Drift on SQLCipher).
///
/// Open it with `openLenDenDatabase` from `db_connection.dart` on the phone;
/// tests pass an in-memory executor.
@DriftDatabase(tables: <Type>[Persons, Groups, GroupMembers, Bills, Entries, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Net balance per friend, computed in SQL (never stored).
  /// Plus: the friend owes the user. Minus: the user owes the friend.
  Stream<Map<String, Money>> watchBalances() {
    final net = CustomExpression<int>(
      "SUM(CASE WHEN type = 'gave' THEN amount_paise ELSE -amount_paise END)",
    );
    final q = selectOnly(entries)
      ..addColumns(<Expression<Object>>[entries.personId, net])
      ..groupBy(<Expression<Object>>[entries.personId]);
    return q.watch().map(
          (rows) => <String, Money>{
            for (final r in rows) r.read(entries.personId)!: Money(r.read(net) ?? 0),
          },
        );
  }

  /// Totals for Home: what friends owe the user, and what the user owes.
  Stream<({Money get, Money owe, int getFrom, int oweTo})> watchTotals() {
    return watchBalances().map((b) {
      var get = Money.zero, owe = Money.zero;
      var getFrom = 0, oweTo = 0;
      for (final m in b.values) {
        if (m.isPositive) {
          get += m;
          getFrom++;
        } else if (m.isNegative) {
          owe += -m;
          oweTo++;
        }
      }
      return (get: get, owe: owe, getFrom: getFrom, oweTo: oweTo);
    });
  }
}
