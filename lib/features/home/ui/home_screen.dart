import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/open_page.dart';
import '../../../core/period.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/security/security_providers.dart';

import '../../../core/money/money.dart';
import '../../../core/router/root_pages.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/entry_motion.dart';
import '../../../shared/widgets/enter_up.dart';
import '../../../shared/widgets/grow_in_parts.dart';
import '../../ads/ads.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/entry_actions.dart';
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

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin<HomeScreen>, EntryMotion<HomeScreen>, GrowInParts<HomeScreen> {
  late Period _period = Period.month(ref.read(clockProvider)());

  @override
  Period get period => _period;

  /// The total, the card, the month, then the first entries: a piece per
  /// frame, unseen. When all are there ([ScreenReady]) they move in one after
  /// another and the totals roll; moving while still building, they stuttered.
  @override
  int get allParts => 10;

  @override
  Duration get growDelay => Duration.zero;

  /// Everything has moved in. From here on lines come and go as [EntryMotion]
  /// says.
  bool _entered = false;
  final ValueNotifier<bool> _show = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _show.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final totals = ref.watch(homeTotalsProvider);
    final loaded = totals.hasValue || totals.hasError;
    final t = totals.value ?? (get: Money.zero, owe: Money.zero, getFrom: 0, oweTo: 0);
    final entries = watchEntries();
    final now = ref.watch(clockProvider)();
    final overall = t.get - t.owe;
    final dir = overall.isPositive
        ? MoneyDirection.get
        : (overall.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    final pieces = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: Ld.space4),
          // Nothing is claimed until the total has been read.
          Opacity(
            opacity: loaded ? 1 : 0,
            child: Text(switch (dir) {
              MoneyDirection.get => "Overall, you'll get",
              MoneyDirection.owe => 'Overall, you owe',
              MoneyDirection.neutral => 'Overall, all settled',
            }, style: LdType.caption.copyWith(color: c.textSecondary)),
          ),
          const SizedBox(height: Ld.space1),
          // Its own node, so screen readers don't run it into the line above.
          Semantics(
            container: true,
            child: AmountText(
              overall.abs(),
              style: LdType.hero,
              smallSymbol: true,
              direction: dir,
              showSign: true,
              roll: true,
              arrive: _entered,
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: Ld.space5),
        child: _SplitCard(totals: t, arrive: _entered),
      ),
      Padding(
        padding: const EdgeInsets.only(top: Ld.space6),
        child: PeriodHeader(
          items: entries ?? const <EntryItem>[],
          period: _period,
          now: now,
          onChanged: (p) => setState(() => _period = p),
          onOpen: () async {
            final p = await showPeriodSheet(context, current: _period, now: now);
            if (p != null) setState(() => _period = p);
          },
        ),
      ),
      if (entries != null && drawnEntries.isEmpty)
        sliding(
          EmptyState(
            icon: Icons.receipt_long_rounded,
            title: 'No entries ${_period.inWords()}',
            message: 'Tap + to add money you gave or took.',
          ),
        )
      else
        ...entryDayTiles(
          motion: this,
          now: now,
          // A Bill tile opens its group, or the friend if it has none (PRD).
          onTap: (e) =>
              e.billGroupId != null ? openGroup(context, e.billGroupId!) : openFriend(context, e.row.personId),
          onEdit: (e) => editEntry(context, e),
          onDelete: (e) => deleteEntryWithUndo(context, ref, e, onHome: true),
        ),
      const AdBanner(),
    ];
    final growing = !_entered;
    if (growing && loaded) {
      if (parts >= allParts || parts + 1 >= pieces.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _entered) return;
          setState(() => _entered = true);
          _show.value = true;
          const ScreenReady().dispatch(context);
        });
      } else {
        grow();
      }
    }
    return ScreenScaffold(
      title: 'LenDen',
      titleWidget: Wordmark(
        style: LdType.title.copyWith(color: c.text),
        brand: c.brand,
      ),
      trailing: const LdIconButton(icon: Icons.search_rounded, label: 'Search'),
      children: <Widget>[
        for (final (i, p) in (growing ? pieces.take(parts + 1) : pieces).indexed)
          EnterUp(
            key: p.key,
            enter: growing,
            when: _show,
            delay: Duration(milliseconds: 40 * i),
            child: p,
          ),
      ],
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({required this.totals, required this.arrive});

  final HomeTotals totals;
  final bool arrive;

  static String _people(int n, String prep) => n == 0 ? '$prep no one' : '$prep $n ${n == 1 ? 'friend' : 'friends'}';

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget half(String label, IconData icon, Color color, Money amount, String sub) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(Ld.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LdType.micro.copyWith(color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Ld.space2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AmountText(amount, style: LdType.figure, smallSymbol: true, roll: true, arrive: arrive),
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
