import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/db_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/security/security_providers.dart';
import '../data/lenden_repository.dart';

final lendenRepositoryProvider = Provider<LendenRepository>(
  (ref) => LendenRepository(ref.watch(databaseProvider), clock: ref.watch(clockProvider)),
);

/// Every friend A to Z, with balances.
final friendsProvider = StreamProvider<List<Friend>>(
  (ref) => ref.watch(lendenRepositoryProvider).watchFriends(),
);

/// The 5 friends with the newest entries (PRD Contacts tab: Recent).
final recentFriendsProvider = Provider<List<Friend>>((ref) {
  final all = ref.watch(friendsProvider).value ?? const <Friend>[];
  final withEntries = all.where((f) => f.lastEntryAt != null).toList()
    ..sort((a, b) => b.lastEntryAt!.compareTo(a.lastEntryAt!));
  return withEntries.take(5).toList();
});

final friendProvider = StreamProvider.family<Friend?, String>(
  (ref, id) => ref.watch(lendenRepositoryProvider).watchFriend(id),
);

/// Which entries a list shows: one month, everyone or one friend.
typedef EntriesQuery = ({DateTime month, String? personId});

final monthEntriesProvider = StreamProvider.family<List<EntryItem>, EntriesQuery>((ref, q) {
  final from = DateTime(q.month.year, q.month.month);
  final to = DateTime(q.month.year, q.month.month + 1, 0);
  return ref.watch(lendenRepositoryProvider).watchEntries(from: from, to: to, personId: q.personId);
});

/// What a list of entries adds up to: "You gave ₹X · You took ₹Y".
/// Settlements are paying back, not lending, so they don't count (as in
/// screen 4, and like the day headers).
({Money gave, Money took}) sumEntries(List<EntryItem> items) {
  var gave = Money.zero, took = Money.zero;
  for (final e in items) {
    if (e.row.isSettlement) continue;
    if (e.type == EntryType.gave) {
      gave += e.amount;
    } else {
      took += e.amount;
    }
  }
  return (gave: gave, took: took);
}
