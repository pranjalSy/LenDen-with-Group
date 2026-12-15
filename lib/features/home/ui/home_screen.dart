import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/db/db_providers.dart';

import '../../../core/money/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';

/// Home tab: the all-time balance, You'll get / You owe, then this month's
/// entries as separate tiles grouped by day.
///
/// The totals are live from the database; the month list comes in Phase 4.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _month.year == now.year && _month.month == now.month;
  }

  void _shift(int by) => setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final t = ref.watch(homeTotalsProvider).value ??
        (get: Money.zero, owe: Money.zero, getFrom: 0, oweTo: 0);
    final overall = t.get - t.owe;
    final dir = overall.isPositive
        ? MoneyDirection.get
        : (overall.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    return ScreenScaffold(
      title: 'LenDen',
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
        AmountText(overall.abs(), style: LdType.hero, smallSymbol: true, direction: dir, showSign: true),
        const SizedBox(height: Ld.space5),
        _SplitCard(totals: t),
        const SizedBox(height: Ld.space6),
        _MonthBar(
          month: _month,
          onPrev: () => _shift(-1),
          onNext: _isCurrentMonth ? null : () => _shift(1),
        ),
        const SizedBox(height: Ld.space3),
        Row(
          children: <Widget>[
            Text('This month', style: LdType.caption.copyWith(color: c.textSecondary)),
            const Spacer(),
            Text('You gave ', style: LdType.caption.copyWith(color: c.get)),
            const AmountText(Money.zero, style: LdType.caption, direction: MoneyDirection.get, colorAmount: true),
            const SizedBox(width: Ld.space3),
            Text('You took ', style: LdType.caption.copyWith(color: c.owe)),
            const AmountText(Money.zero, style: LdType.caption, direction: MoneyDirection.owe, colorAmount: true),
          ],
        ),
        EmptyState(
          icon: Icons.receipt_long_rounded,
          title: 'No entries in ${DateFormat('MMMM').format(_month)}',
          message: 'Tap + to add money you gave or took.',
        ),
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
                  Text(label, style: LdType.micro.copyWith(color: color)),
                ]),
                const SizedBox(height: Ld.space2),
                AmountText(amount, style: LdType.figure, smallSymbol: true),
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

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.month, required this.onPrev, required this.onNext});

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Row(
      children: <Widget>[
        Material(
          color: c.surface3,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {}, // Calendar sheet: Phase 4.
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Ld.space4, Ld.space2, Ld.space3, Ld.space2),
              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                Text(DateFormat('MMMM y').format(month), style: LdType.headline.copyWith(color: c.text)),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 22, color: c.textSecondary),
              ]),
            ),
          ),
        ),
        const Spacer(),
        LdIconButton(icon: Icons.chevron_left_rounded, label: 'Previous month', onTap: onPrev),
        const SizedBox(width: Ld.space2),
        LdIconButton(icon: Icons.chevron_right_rounded, label: 'Next month', onTap: onNext),
      ],
    );
  }
}
