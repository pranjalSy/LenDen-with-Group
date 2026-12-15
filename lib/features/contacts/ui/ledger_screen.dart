import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/period.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/entry_actions.dart';
import '../../lenden/logic/lenden_providers.dart';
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

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
  late Period _period = Period.month(ref.read(clockProvider)());

  void _addEntry(String id) => context.push('/entry/new?kind=gave&personId=$id');

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final friendAsync = ref.watch(friendProvider(widget.personId));
    final friend = friendAsync.value;
    final items =
        ref.watch(periodEntriesProvider((period: _period, personId: widget.personId))).value ?? const <EntryItem>[];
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
            Align(
              alignment: Alignment.centerLeft,
              child: LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => context.pop()),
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
            AmountText(b.abs(), style: LdType.hero, smallSymbol: true, direction: dir, showSign: true),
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
            PeriodBar(
              period: _period,
              now: now,
              onChanged: (p) => setState(() => _period = p),
              onOpen: () async {
                final p = await showPeriodSheet(context, current: _period, now: now, personId: friend.id);
                if (p != null) setState(() => _period = p);
              },
            ),
            const SizedBox(height: Ld.space3),
            MonthSummary(items: items, label: _period.summaryLabel(now)),
            if (items.isEmpty)
              EmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'Nothing with $first ${_period.inWords()}',
                message: 'Entries you add with $first show up here.',
              )
            else
              EntryDayList(
                items: items,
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
