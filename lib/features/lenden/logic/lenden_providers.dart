import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/db_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/period.dart';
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

/// Which entries a list shows: a period, everyone or one friend.
typedef EntriesQuery = ({Period period, String? personId});

final periodEntriesProvider = StreamProvider.family<List<EntryItem>, EntriesQuery>((ref, q) {
  return ref
      .watch(lendenRepositoryProvider)
      .watchEntries(from: q.period.from, to: q.period.to, personId: q.personId);
});

/// Days with entries in a year ('YYYY-MM-DD'), for the calendar's dots.
final entryDatesProvider = StreamProvider.family<Set<String>, ({int year, String? personId})>((ref, q) {
  return ref.watch(lendenRepositoryProvider).watchEntryDates(
        from: DateTime(q.year),
        to: DateTime(q.year, 12, 31),
        personId: q.personId,
      );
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

/// A friend's net inside one group, live (Settle up on a group).
final groupNetProvider = StreamProvider.family<Money, ({String groupId, String personId})>(
  (ref, q) => ref.watch(lendenRepositoryProvider).watchGroupNet(q.groupId, q.personId),
);
