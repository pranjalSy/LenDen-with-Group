import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/period.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/entry_motion.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/entry_actions.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../../import_export/ui/pdf_export.dart';
import '../../lenden/ui/period_sheet.dart';
import '../../lenden/ui/settle_sheet.dart';

/// A friend's ledger (screen 4): their all-time net, then every entry with
/// them month by month.
class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key, required this.personId});

  final String personId;

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen>
    with SingleTickerProviderStateMixin<LedgerScreen>, EntryMotion<LedgerScreen> {
  late Period _period = Period.month(ref.read(clockProvider)());

  @override
  Period get period => _period;

  void _addEntry(String id) => context.push('/entry/new?kind=gave&personId=$id');

  /// The ⋯ menu: Export PDF, Delete friend.
  Future<void> _more(Friend f) async {
    final c = context.ld;
    final pick = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: c.sheet,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Ld.space4),
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          ListTile(
            leading: Icon(Icons.picture_as_pdf_rounded, color: c.text),
            title: Text('Export PDF', style: LdType.rowTitle.copyWith(color: c.text)),
            onTap: () => Navigator.pop(context, 'pdf'),
          ),
          ListTile(
            leading: Icon(Icons.delete_rounded, color: c.danger),
            title: Text('Delete ${f.firstName}', style: LdType.rowTitle.copyWith(color: c.danger)),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ]),
      ),
    );
    if (pick == 'delete' && mounted) await _delete(f);
    if (pick == 'pdf' && mounted) await exportPdf(context, ref, personId: f.id);
  }

  /// Asks first (with a warning when money is still open), then deletes the
  /// friend and all their entries. This can't be undone.
  Future<void> _delete(Friend f) async {
    final repo = ref.read(lendenRepositoryProvider);
    final fmt = ref.read(moneyFormatterProvider);
    final count = await repo.entryCount(f.id);
    if (!mounted) return;
    final c = context.ld;
    final b = f.balance;
    final open = b.isZero
        ? null
        : (b.isPositive
            ? '${f.firstName} still owes you ${fmt.format(b)}.'
            : 'You still owe ${f.firstName} ${fmt.format(-b)}.');
    final entries = count == 0
        ? 'They have no entries.'
        : 'Their $count ${count == 1 ? 'entry' : 'entries'} will be deleted too.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: open == null ? null : Icon(Icons.warning_amber_rounded, color: c.owe),
        title: Text('Delete ${f.name}?'),
        content: Text(<String>[?open, entries, "This can't be undone."].join(' ')),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: c.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    await repo.deletePerson(f.id);
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, Ld.sizeTabbar + 18 + Ld.space3),
      backgroundColor: c.snack,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
      content: Text('Deleted ${f.name}', style: LdType.label.copyWith(color: c.onSnack)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final friendAsync = ref.watch(friendProvider(widget.personId));
    final friend = friendAsync.value;
    final entries = watchEntries(personId: widget.personId);
    final now = ref.watch(clockProvider)();

    if (friend == null) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Ld.space5),
            child: Align(
              alignment: Alignment.topLeft,
              child: LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => context.pop()),
            ),
          ),
        ),
      );
    }

    final b = friend.balance;
    final dir = b.isPositive ? MoneyDirection.get : (b.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    final first = friend.firstName;
    final heroLabel = switch (dir) {
      MoneyDirection.get => '$first owes you',
      MoneyDirection.owe => 'You owe $first',
      MoneyDirection.neutral => 'All settled with $first',
    };

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, Ld.space10),
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => context.pop()),
                LdIconButton(icon: Icons.more_horiz_rounded, label: 'More', onTap: () => _more(friend)),
              ],
            ),
            const SizedBox(height: Ld.space4),
            Row(children: <Widget>[
              Avatar(name: friend.name, size: 48),
              const SizedBox(width: Ld.space3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(friend.name, style: LdType.headline.copyWith(color: c.text)),
                  ),
                  if (friend.phone != null)
                    Text(friend.phone!, style: LdType.caption.copyWith(color: c.textSecondary)),
                ]),
              ),
            ]),
            const SizedBox(height: Ld.space5),
            Text(heroLabel, style: LdType.caption.copyWith(color: c.textSecondary)),
            const SizedBox(height: Ld.space1),
            AmountText(b.abs(), style: LdType.hero, smallSymbol: true, direction: dir, showSign: true, roll: true),
            const SizedBox(height: Ld.space4),
            if (b.isZero)
              PrimaryButton(label: 'Add entry', icon: Icons.add_rounded, onPressed: () => _addEntry(friend.id))
            else
              Row(children: <Widget>[
                Expanded(
                  child: PrimaryButton(
                    label: 'Settle up',
                    icon: Icons.check_rounded,
                    onPressed: () => showSettleSheet(context, personId: friend.id),
                  ),
                ),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: SecondaryButton(label: 'Add entry', icon: Icons.add_rounded, onPressed: () => _addEntry(friend.id)),
                ),
              ]),
            const SizedBox(height: Ld.space6),
            PeriodHeader(
              items: entries ?? const <EntryItem>[],
              period: _period,
              now: now,
              onChanged: (p) => setState(() => _period = p),
              onOpen: () async {
                final p = await showPeriodSheet(context, current: _period, now: now, personId: friend.id);
                if (p != null) setState(() => _period = p);
              },
            ),
            if (entries != null && drawnEntries.isEmpty)
              sliding(EmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'Nothing with $first ${_period.inWords()}',
                message: 'Entries you add with $first show up here.',
              ))
            else
              ...entryDayTiles(
                motion: this,
                now: now,
                onEdit: (e) => editEntry(context, e),
                onDelete: (e) => deleteEntryWithUndo(context, ref, e, onHome: false),
              ),
          ],
        ),
      ),
    );
  }
}
