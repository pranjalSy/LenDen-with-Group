import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/open_page.dart';
import '../../../core/money/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/ui/settle_sheet.dart';
import '../data/groups_repository.dart';
import '../logic/groups_providers.dart';
import 'group_icon.dart';
import '../../../shared/widgets/amount_slot.dart';

/// Group detail (screen 7): only this group's numbers. What you'll get,
/// total spent, your share, what was paid back, each member's amount and
/// every bill. Edit from the pencil.
class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  Future<void> _settle(BuildContext context, WidgetRef ref, GroupView g) async {
    final open = g.members.where((m) => !m.net.isZero).toList();
    if (open.isEmpty) return;
    var personId = open.first.personId;
    if (open.length > 1) {
      final c = context.ld;
      final fmt = ref.read(moneyFormatterProvider);
      final picked = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        useSafeArea: true,
        backgroundColor: c.sheet,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
        builder: (context) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(Ld.space4),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(Ld.space2, 0, Ld.space2, Ld.space3),
              child: Semantics(
                header: true,
                child: Text('Settle with', style: LdType.headline.copyWith(color: c.text)),
              ),
            ),
            for (final m in open)
              ListTile(
                leading: Avatar(name: m.name),
                title: Text(m.name, style: LdType.rowTitle.copyWith(color: c.text)),
                subtitle: Text(m.net.isPositive ? "You'll get ${fmt.format(m.net)}" : 'You owe ${fmt.format(-m.net)}'),
                onTap: () => Navigator.pop(context, m.personId),
              ),
          ],
        ),
      );
      if (picked == null) return;
      personId = picked;
    }
    if (!context.mounted) return;
    await showSettleSheet(context, personId: personId, groupId: groupId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final g = ref.watch(groupViewProvider(groupId)).value;
    if (g == null) {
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
    final net = g.net;
    final dir = net.isPositive ? MoneyDirection.get : (net.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
    final heroLabel = switch (dir) {
      MoneyDirection.get => "In this group, you'll get",
      MoneyDirection.owe => 'In this group, you owe',
      MoneyDirection.neutral => 'All settled in this group',
    };
    final canSettle = g.members.any((m) => !m.net.isZero);

    // Bills and this group's settlements, newest first.
    final activity =
        <({DateTime date, int created, Widget tile})>[
          for (final b in g.bills)
            (
              date: b.date,
              created: b.row.createdAt,
              tile: _ActivityTile(
                icon: Icons.receipt_long_rounded,
                title: b.title,
                sub: '${DateFormat('d MMM').format(b.date)} · ${b.people} people',
                amount: b.total,
                word: 'You paid',
                label:
                    '${b.title}, ${DateFormat('d MMMM').format(b.date)}, ${b.people} people, you paid ${fmt.format(b.total)}',
                onTap: () => context.push('/bills/${b.row.id}'),
              ),
            ),
          for (final s in g.settlements)
            (
              date: s.date,
              created: s.row.createdAt,
              tile: _ActivityTile(
                icon: Icons.check_rounded,
                title: EntryTile.headline(s),
                sub: '${DateFormat('d MMM').format(s.date)} · Settlement',
                amount: s.amount,
                label: '${EntryTile.headline(s)}, ${DateFormat('d MMMM').format(s.date)}, ${fmt.format(s.amount)}',
              ),
            ),
        ]..sort((a, b) {
          final d = b.date.compareTo(a.date);
          return d != 0 ? d : b.created.compareTo(a.created);
        });

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, Ld.space10),
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => context.pop()),
                LdIconButton(
                  icon: Icons.edit_rounded,
                  label: 'Edit group',
                  onTap: () => context.push('/groups/$groupId/edit'),
                ),
              ],
            ),
            const SizedBox(height: Ld.space4),
            Row(
              children: <Widget>[
                GroupIcon(kind: g.row.iconKind, value: g.row.iconValue, size: 52),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(g.row.name, style: LdType.headline.copyWith(color: c.text)),
                      ),
                      Text(
                        '${g.people} people · ${g.bills.length} ${g.bills.length == 1 ? 'bill' : 'bills'}',
                        style: LdType.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Ld.space5),
            Text(heroLabel, style: LdType.caption.copyWith(color: c.textSecondary)),
            const SizedBox(height: Ld.space1),
            AmountText(net.abs(), style: LdType.hero, smallSymbol: true, direction: dir, showSign: true, roll: true),
            const SizedBox(height: Ld.space4),
            LdCard(
              padding: const EdgeInsets.symmetric(vertical: Ld.space3),
              child: IntrinsicHeight(
                child: Row(
                  children: <Widget>[
                    _Stat(label: 'Total spent', value: g.totalSpent),
                    VerticalDivider(width: 1, color: c.hairline),
                    _Stat(label: 'Your share', value: g.yourShare),
                    VerticalDivider(width: 1, color: c.hairline),
                    _Stat(label: 'Paid back', value: g.paidBack),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Ld.space4),
            Row(
              children: <Widget>[
                Expanded(
                  child: PrimaryButton(
                    label: 'Split a bill',
                    icon: Icons.call_split_rounded,
                    onPressed: () => context.push('/entry/new?kind=split&groupId=$groupId'),
                  ),
                ),
                if (canSettle) ...<Widget>[
                  const SizedBox(width: Ld.space3),
                  Expanded(
                    child: SecondaryButton(
                      label: 'Settle up',
                      icon: Icons.check_rounded,
                      onPressed: () => _settle(context, ref, g),
                    ),
                  ),
                ],
              ],
            ),
            _Section(title: 'Members', trailing: 'From this group only'),
            LdCard(
              child: Column(
                children: <Widget>[
                  for (final m in g.members) ...<Widget>[
                    _MemberLine(line: m, onTap: () => openFriend(context, m.personId)),
                    Divider(height: 1, indent: 68, color: c.hairline),
                  ],
                  _YouLine(paid: g.totalSpent, share: g.yourShare),
                ],
              ),
            ),
            _Section(title: 'Bills', trailing: '${g.bills.length}'),
            if (activity.isEmpty)
              const EmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'No bills yet',
                message: 'Split a bill with this group and it shows up here.',
              )
            else
              for (final a in activity)
                Padding(
                  padding: const EdgeInsets.only(bottom: Ld.spaceTile),
                  child: a.tile,
                ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space3),
      child: Row(
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(title, style: LdType.headline.copyWith(color: c.text)),
          ),
          const SizedBox(width: Ld.space3),
          Expanded(
            child: Text(
              trailing,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LdType.caption.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final Money value;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Ld.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LdType.micro.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: AmountText(value, style: LdType.amount),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberLine extends ConsumerWidget {
  const _MemberLine({required this.line, required this.onTap});

  final GroupMemberLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final m = line;
    final sub = m.bills == 0 && m.paidBack.isZero
        ? 'No bills yet'
        : (m.paidBack.isZero
              ? '${fmt.format(m.billed)} across ${m.bills} ${m.bills == 1 ? 'bill' : 'bills'}'
              : '${fmt.format(m.billed)}, paid back ${fmt.format(m.paidBack)}');
    final dir = m.net.isPositive
        ? MoneyDirection.get
        : (m.net.isNegative ? MoneyDirection.owe : MoneyDirection.neutral);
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
      label: '${m.name}, $sub, ${m.net.isZero ? word : '$word ${fmt.format(m.net.abs())}'}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Ld.sizeRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
            child: Row(
              children: <Widget>[
                Avatar(name: m.name),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        m.name,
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
                const SizedBox(width: Ld.space2),
                AmountSlot(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        AmountText(
                          m.net.abs(),
                          style: LdType.amount,
                          direction: dir,
                          showSign: !m.net.isZero,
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
    );
  }
}

class _YouLine extends ConsumerWidget {
  const _YouLine({required this.paid, required this.share});

  final Money paid;
  final Money share;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    return Semantics(
      container: true,
      label: 'You, paid ${fmt.format(paid)} in all, your share ${fmt.format(share)}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Ld.sizeRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
          child: Row(
            children: <Widget>[
              const Avatar(name: 'Me'),
              const SizedBox(width: Ld.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('You', style: LdType.rowTitle.copyWith(color: c.text)),
                    Text('Paid ${fmt.format(paid)} in all', style: LdType.caption.copyWith(color: c.textSecondary)),
                  ],
                ),
              ),
              AmountSlot(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      AmountText(share, style: LdType.amount),
                      Text('Your share', style: LdType.micro.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.icon,
    required this.title,
    required this.sub,
    required this.amount,
    required this.label,
    this.word,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String sub;
  final Money amount;
  final String label;
  final String? word;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      container: true,
      button: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ld.radiusCard),
          side: BorderSide(color: c.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Ld.sizeRow),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.surface3, shape: BoxShape.circle),
                    child: Icon(icon, size: 20, color: c.textSecondary),
                  ),
                  const SizedBox(width: Ld.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LdType.rowTitle.copyWith(color: c.text),
                        ),
                        Text(sub, style: LdType.caption.copyWith(color: c.textSecondary)),
                      ],
                    ),
                  ),
                  AmountSlot(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          AmountText(amount, style: LdType.amount),
                          if (word != null) Text(word!, style: LdType.micro.copyWith(color: c.textSecondary)),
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
