import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/open_page.dart';
import '../../../core/money/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../ads/ads.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/rise_in.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../data/groups_repository.dart';
import '../logic/groups_providers.dart';
import 'group_icon.dart';
import '../../../shared/widgets/amount_slot.dart';

/// Groups tab (screen 6): every saved group as its own tile, with what the
/// user gets from that group's bills.
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final read = ref.watch(groupsProvider);
    final groups = read.value ?? const <GroupSummary>[];
    final all = groups.fold(Money.zero, (a, g) => a + g.net);
    void add() => context.push('/groups/new');

    return ScreenScaffold(
      title: 'Groups',
      trailing: LdIconButton(icon: Icons.group_add_rounded, label: 'New group', onTap: add),
      children: <Widget>[
        // Only once they have been read: "No groups yet" used to blink up first.
        if (groups.isEmpty && !read.isLoading)
          EmptyState(
            icon: Icons.groups_rounded,
            title: 'No groups yet',
            message: 'Make a group for friends you often split bills with.',
            action: FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.group_add_rounded, size: 20),
              label: const Text('New group'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, Ld.sizeControl)),
            ),
          )
        else if (groups.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space2, Ld.space1, Ld.space3),
            child: Text(
              '${groups.length} ${groups.length == 1 ? 'group' : 'groups'}'
              '${all.isZero ? '' : (all.isPositive ? " · you'll get ${fmt.format(all)} in all" : ' · you owe ${fmt.format(-all)} in all')}',
              style: LdType.caption.copyWith(color: c.textSecondary),
            ),
          ),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: Ld.spaceTile),
              child: RiseIn(child: _GroupTile(group: g, onTap: () => openGroup(context, g.id))),
            ),
          const AdBanner(),
        ],
      ],
    );
  }
}

class _GroupTile extends ConsumerWidget {
  const _GroupTile({required this.group, required this.onTap});

  final GroupSummary group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final g = group;
    final sub =
        '${g.people} people · ${g.lastBill == null ? 'no bills yet' : 'last bill ${DateFormat('d MMM').format(g.lastBill!)}'}';
    final dir = g.net.isPositive
        ? MoneyDirection.get
        : (g.net.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    final word = switch (dir) {
      MoneyDirection.get => "You'll get",
      MoneyDirection.owe => 'You owe',
      MoneyDirection.neutral => 'Settled',
    };
    final color = switch (dir) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      MoneyDirection.neutral => c.textSecondary,
    };
    return Semantics(
      container: true,
      button: true,
      label: '${g.name}, $sub, ${g.net.isZero ? word : '$word ${fmt.format(g.net.abs())}'}',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        builder: (onPress) => Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ld.radiusCard),
          side: BorderSide(color: c.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onHighlightChanged: onPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
            child: Row(
              children: <Widget>[
                GroupIcon(kind: g.iconKind, value: g.iconValue),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        g.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LdType.rowTitle.copyWith(color: c.text),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LdType.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Ld.space3),
                AmountSlot(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        AmountText(
                          g.net.abs(),
                          style: LdType.amount,
                          direction: dir,
                          showSign: !g.net.isZero,
                          colorAmount: true,
                        ),
                        Text(word, style: LdType.micro.copyWith(color: color)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
