import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/router/open_page.dart';
import '../../../core/money/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../groups/ui/group_icon.dart';
import '../data/bills_repository.dart';
import '../logic/split_providers.dart';
import '../../../shared/widgets/amount_slot.dart';

/// Bill detail: what was paid, who owes what, and the note. Edit opens the
/// Group form on this bill; Delete removes the bill and every share.
class BillDetailScreen extends ConsumerWidget {
  const BillDetailScreen({super.key, required this.billId});

  final String billId;

  Future<void> _delete(BuildContext context, WidgetRef ref, BillView b) async {
    final c = context.ld;
    final name = b.title ?? 'this bill';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $name?'),
        content: Text(
          b.shares.isEmpty
              ? "This can't be undone."
              : "Each friend's share (${b.shares.length}) leaves their ledger too. This can't be undone.",
        ),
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
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    await ref.read(billsRepositoryProvider).deleteBill(b.row.id);
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, Ld.sizeTabbar + 18 + Ld.space3),
        backgroundColor: c.snack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
        content: Text('Deleted ${b.title ?? 'the bill'}', style: LdType.label.copyWith(color: c.onSnack)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final b = ref.watch(billViewProvider(billId)).value;
    if (b == null) {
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
    final n = b.shares.length;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, Ld.space10),
          children: <Widget>[
            Row(
              children: <Widget>[
                LdIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => context.pop()),
                const Spacer(),
                LdIconButton(
                  icon: Icons.edit_rounded,
                  label: 'Edit bill',
                  onTap: () => context.push('/bills/${b.row.id}/edit'),
                ),
                const SizedBox(width: Ld.space2),
                LdIconButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete bill',
                  onTap: () => _delete(context, ref, b),
                ),
              ],
            ),
            const SizedBox(height: Ld.space4),
            Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: c.brandTint, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.receipt_long_rounded, color: c.brand),
                ),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(b.title ?? 'Bill', style: LdType.headline.copyWith(color: c.text)),
                      ),
                      Text(
                        '${DateFormat('d MMM y').format(b.date)} · ${b.people} people',
                        style: LdType.caption.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (b.group != null) ...<Widget>[
              const SizedBox(height: Ld.space3),
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: 'Group ${b.group!.name}',
                  onTap: () => openGroup(context, b.group!.id),
                  excludeSemantics: true,
                  child: Material(
                    color: c.surface3,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => openGroup(context, b.group!.id),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space1, Ld.space3, Ld.space1),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            GroupIcon(kind: b.group!.iconKind, value: b.group!.iconValue, size: 28),
                            const SizedBox(width: Ld.space2),
                            Flexible(
                              child: Text(
                                b.group!.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: LdType.label.copyWith(color: c.text),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: Ld.space5),
            Text('You paid', style: LdType.caption.copyWith(color: c.textSecondary)),
            const SizedBox(height: Ld.space1),
            AmountText(b.total, style: LdType.hero, smallSymbol: true),
            const SizedBox(height: Ld.space1),
            Text(
              n == 0
                  ? 'No friend in this bill'
                  : "You'll get ${fmt.format(b.friendsTotal)} from $n ${n == 1 ? 'friend' : 'friends'}",
              style: LdType.label.copyWith(color: n == 0 ? c.textSecondary : c.get),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space3),
              child: Semantics(
                header: true,
                child: Text('Shares', style: LdType.headline.copyWith(color: c.text)),
              ),
            ),
            LdCard(
              child: Column(
                children: <Widget>[
                  _ShareRow(
                    name: 'You',
                    avatarName: 'Me',
                    sub: b.row.userIncluded ? 'Your share' : 'Not in this bill (paid only)',
                    amount: b.userShare,
                    dir: MoneyDirection.neutral,
                  ),
                  for (final s in b.shares) ...<Widget>[
                    Divider(height: 1, indent: 68, color: c.hairline),
                    _ShareRow(
                      name: s.name,
                      avatarName: s.name,
                      sub: s.locked ? 'Edited share · owes you' : 'Owes you',
                      amount: s.share,
                      dir: MoneyDirection.get,
                      onTap: () => openFriend(context, s.personId),
                    ),
                  ],
                ],
              ),
            ),
            if (b.note != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space3),
                child: Semantics(
                  header: true,
                  child: Text('Note', style: LdType.headline.copyWith(color: c.text)),
                ),
              ),
              LdCard(
                padding: const EdgeInsets.all(Ld.space4),
                child: Text(b.note!, style: LdType.body.copyWith(color: c.text)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShareRow extends ConsumerWidget {
  const _ShareRow({
    required this.name,
    required this.avatarName,
    required this.sub,
    required this.amount,
    required this.dir,
    this.onTap,
  });

  final String name;
  final String avatarName;
  final String sub;
  final Money amount;
  final MoneyDirection dir;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    return Semantics(
      container: true,
      button: onTap != null,
      label: '$name, $sub, ${fmt.format(amount)}',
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
                Avatar(name: avatarName),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name,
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
                    child: AmountText(
                      amount,
                      style: LdType.amount,
                      direction: dir,
                      showSign: dir == MoneyDirection.get,
                      colorAmount: true,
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
