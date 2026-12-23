import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/period.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/security/security_providers.dart';

import '../../../core/money/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../ads/ads.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/entry_actions.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../../lenden/ui/period_sheet.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../../../shared/widgets/wordmark.dart';

/// Home tab: the all-time balance, You'll get / You owe, then this month's
/// entries as separate tiles grouped by day.
///
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late Period _period = Period.month(ref.read(clockProvider)());

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final t = ref.watch(homeTotalsProvider).value ??
        (get: Money.zero, owe: Money.zero, getFrom: 0, oweTo: 0);
    final items = ref.watch(periodEntriesProvider((period: _period, personId: null))).value ?? const <EntryItem>[];
    final now = ref.watch(clockProvider)();
    final overall = t.get - t.owe;
    final dir = overall.isPositive
        ? MoneyDirection.get
        : (overall.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    return ScreenScaffold(
      title: 'LenDen',
      titleWidget: Wordmark(style: LdType.title.copyWith(color: c.text), brand: c.brand),
      trailing: const LdIconButton(icon: Icons.search_rounded, label: 'Search'),
      children: <Widget>[
        const SizedBox(height: Ld.space4),
        Text(
          switch (dir) {
            MoneyDirection.get => "Overall, you'll get",
            MoneyDirection.owe => 'Overall, you owe',
            MoneyDirection.neutral => 'Overall, all settled',
          },
          style: LdType.caption.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: Ld.space1),
        AmountText(overall.abs(), style: LdType.hero, smallSymbol: true, direction: dir, showSign: true, roll: true),
        const SizedBox(height: Ld.space5),
        _SplitCard(totals: t),
        const SizedBox(height: Ld.space6),
        PeriodHeader(
          items: items,
          period: _period,
          now: now,
          onChanged: (p) => setState(() => _period = p),
          onOpen: () async {
            final p = await showPeriodSheet(context, current: _period, now: now);
            if (p != null) setState(() => _period = p);
          },
        ),
        if (items.isEmpty)
          EmptyState(
            icon: Icons.receipt_long_rounded,
            title: 'No entries ${_period.inWords()}',
            message: 'Tap + to add money you gave or took.',
          )
        else
          ...entryDayTiles(
            items: items,
            now: now,
            // A Bill tile opens its group, or the friend if it has none (PRD).
            onTap: (e) => context.push(
              e.billGroupId != null ? '/groups/${e.billGroupId}' : '/contacts/${e.row.personId}',
            ),
            onEdit: (e) => editEntry(context, e),
            onDelete: (e) => deleteEntryWithUndo(context, ref, e, onHome: true),
          ),
        const AdBanner(),
      ],
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({required this.totals});

  final HomeTotals totals;

  static String _people(int n, String prep) =>
      n == 0 ? '$prep no one' : '$prep $n ${n == 1 ? 'friend' : 'friends'}';

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget half(String label, IconData icon, Color color, Money amount, String sub) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(Ld.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  Icon(icon, size: 14, color: color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(label,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.micro.copyWith(color: color)),
                  ),
                ]),
                const SizedBox(height: Ld.space2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AmountText(amount, style: LdType.figure, smallSymbol: true, roll: true),
                ),
                const SizedBox(height: 2),
                Text(sub, style: LdType.caption.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
        );
    return LdCard(
      child: IntrinsicHeight(
        child: Row(
          children: <Widget>[
            half("You'll get", Icons.south_west_rounded, c.get, totals.get, _people(totals.getFrom, 'from')),
            VerticalDivider(color: c.hairline, width: 1),
            half('You owe', Icons.north_east_rounded, c.owe, totals.owe, _people(totals.oweTo, 'to')),
          ],
        ),
      ),
    );
  }
}
