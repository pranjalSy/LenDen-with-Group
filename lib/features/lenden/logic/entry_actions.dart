import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feel.dart';
import '../../../core/settings/app_settings.dart';
import '../../../shared/widgets/swipe_actions.dart';
import '../data/lenden_repository.dart';
import '../ui/settle_sheet.dart';
import 'lenden_providers.dart';

/// Edit from a swipe: opens the Lenden form on this entry; a settlement
/// opens Settle up with its amount, and a bill share opens the whole bill
/// in the Group form (PRD "Edit aur delete").
void editEntry(BuildContext context, EntryItem e) {
  if (e.row.billId != null) {
    context.push('/bills/${e.row.billId}/edit');
  } else if (e.row.isSettlement) {
    showSettleSheet(context, personId: e.row.personId, editing: e);
  } else {
    context.push('/entry/${e.id}/edit');
  }
}

/// Delete from a swipe: deletes at once (no confirm), then offers Undo for
/// 5 seconds, which puts the very same row back (TRD "Delete aur Undo").
Future<void> deleteEntryWithUndo(BuildContext context, WidgetRef ref, EntryItem e, {required bool onHome}) async {
  final repo = ref.read(lendenRepositoryProvider);
  final amount = ref.read(moneyFormatterProvider).format(e.amount);
  final removed = await repo.deleteEntry(e.id);
  if (removed == null || !context.mounted) return;
  Feel.deleted();
  final name = e.personName.split(' ').first;
  showUndoSnack(
    context,
    message: onHome ? "Deleted $name's $amount" : 'Deleted $amount entry',
    aboveNav: onHome,
    onUndo: () => repo.restoreEntry(removed),
  );
}
