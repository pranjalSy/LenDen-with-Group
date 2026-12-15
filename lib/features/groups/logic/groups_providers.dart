import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/db_providers.dart';
import '../../../core/security/security_providers.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/groups_repository.dart';

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepository(
    ref.watch(databaseProvider),
    ref.watch(lendenRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Every saved group, A to Z, live.
final groupsProvider = StreamProvider<List<GroupSummary>>(
  (ref) => ref.watch(groupsRepositoryProvider).watchGroups(),
);

/// One group's own numbers, live (Group detail).
final groupViewProvider = StreamProvider.family<GroupView?, String>(
  (ref, id) => ref.watch(groupsRepositoryProvider).watchGroupView(id),
);
