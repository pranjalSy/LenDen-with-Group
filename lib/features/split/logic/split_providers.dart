import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/db_providers.dart';
import '../../../core/security/security_providers.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/bills_repository.dart';

final billsRepositoryProvider = Provider<BillsRepository>(
  (ref) => BillsRepository(
    ref.watch(databaseProvider),
    ref.watch(lendenRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// One saved bill, live (Bill detail).
final billViewProvider = StreamProvider.family<BillView?, String>(
  (ref, id) => ref.watch(billsRepositoryProvider).watchBill(id),
);
