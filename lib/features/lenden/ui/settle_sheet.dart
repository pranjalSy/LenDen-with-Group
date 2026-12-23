import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../../shared/widgets/swipe_actions.dart';
import '../data/lenden_repository.dart';
import '../logic/lenden_providers.dart';

/// Opens Settle up (screens 11, 11e, 11f) for [personId]. With [editing],
/// it changes that settlement's amount instead of adding one.
///
/// A new settlement then shows the Undo bar (screen 11c) on [context]'s
/// screen; [aboveNav] lifts it over the tab bar.
Future<void> showSettleSheet(
  BuildContext context, {
  required String personId,
  EntryItem? editing,
  String? groupId,
  bool aboveNav = false,
}) async {
  final done = await showModalBottomSheet<_Settled>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.ld.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) => SettleSheet(personId: personId, editing: editing, groupId: groupId),
  );
  if (done == null || !context.mounted) return;
  HapticFeedback.lightImpact();
  showUndoSnack(
    context,
    icon: Icons.check_circle_rounded,
    message: done.message,
    undoneMessage: 'Settlement undone',
    aboveNav: aboveNav,
    onUndo: done.undo,
  );
}

class _Settled {
  const _Settled(this.message, this.undo);
  final String message;
  final Future<void> Function() undo;
}

class SettleSheet extends ConsumerStatefulWidget {
  const SettleSheet({super.key, required this.personId, this.editing, this.groupId});

  final String personId;
  final EntryItem? editing;

  /// Settle only what is owed inside this group (Settle up on a group).
  final String? groupId;

  @override
  ConsumerState<SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends ConsumerState<SettleSheet> {
  final _amount = TextEditingController();
  String? _error;
  bool _busy = false;

  /// Saved: the button shows its tick, then [_close] hands back [_result].
  bool _done = false;
  _Settled? _result;

  void _close() {
    if (mounted) Navigator.pop(context, _result);
  }

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) _amount.text = ref.read(moneyFormatterProvider).number(e.amount).replaceAll(',', '');
    _amount.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(Friend f, Money amount, Money balanceBefore) async {
    final repo = ref.read(lendenRepositoryProvider);
    final fmt = ref.read(moneyFormatterProvider);
    final first = f.firstName;
    setState(() => _busy = true);
    try {
      if (widget.editing != null) {
        await repo.updateSettlement(widget.editing!.id, amount);
        if (mounted) setState(() => _done = true);
        return;
      }
      final id = await repo.settle(f.id, amount, groupId: widget.groupId);
      final message = balanceBefore.isPositive
          ? 'Settled ${fmt.format(amount)} with $first'
          : 'Paid ${fmt.format(amount)} to $first';
      if (mounted) {
        setState(() {
          _result = _Settled(message, () async => repo.deleteEntry(id));
          _done = true;
        });
      }
    } on SettleError catch (e) {
      setState(() => _error = _settleMessage(e, f, balanceBefore));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _settleMessage(SettleError e, Friend f, Money before) {
    final fmt = ref.read(moneyFormatterProvider);
    return switch (e.kind) {
      SettleErrorKind.noFriend => 'This friend was deleted.',
      SettleErrorKind.nothingOwed => 'You and ${f.firstName} are already settled.',
      SettleErrorKind.notPositive => 'The amount must be more than 0.',
      SettleErrorKind.moreThanOwed => before.isPositive
          ? "That's more than ${f.firstName} owes (${fmt.format(e.owed!)})."
          : "That's more than you owe ${f.firstName} (${fmt.format(e.owed!)}).",
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final f = ref.watch(friendProvider(widget.personId)).value;
    if (f == null) return const SizedBox(height: 200);

    // What was owed before this sheet's settlement (for an edit, before it).
    final groupNet =
        widget.groupId == null ? null : ref.watch(groupNetProvider((groupId: widget.groupId!, personId: f.id))).value;
    if (widget.groupId != null && groupNet == null) return const SizedBox(height: 200);
    final balance = groupNet ?? f.balance;
    final before = widget.editing == null ? balance : balance - widget.editing!.signed;
    final owed = before.abs();
    final theyOwe = before.isPositive;
    final first = f.firstName;
    final editing = widget.editing != null;

    final typed = _amount.text.trim();
    final parsed = typed.isEmpty ? null : Money.parseEntry(typed);
    String? error = _error;
    Money? part;
    if (parsed != null && error == null) {
      if (parsed.error != null) {
        error = switch (parsed.error!) {
          MoneyParseError.tooManyDecimals => 'Use at most 2 digits after the point.',
          MoneyParseError.tooSmall => 'The amount must be more than 0.',
          _ => 'Enter a valid amount, like 250 or 99.50.',
        };
      } else if (parsed.value! > owed) {
        error = theyOwe
            ? "That's more than $first owes (${fmt.format(owed)})."
            : "That's more than you owe $first (${fmt.format(owed)}).";
      } else {
        part = parsed.value;
      }
    }
    final left = part == null ? null : owed - part;
    final fullLabel = theyOwe ? 'Settle full ${fmt.format(owed)}' : 'Paid back ${fmt.format(owed)} in full';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space2, Ld.space5, Ld.space5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: Ld.space3),
            Row(children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(editing ? 'Edit settlement' : 'Settle up', style: LdType.headline.copyWith(color: c.text)),
                ),
              ),
              LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.pop(context)),
            ]),
            const SizedBox(height: Ld.space4),
            Row(children: <Widget>[
              Avatar(name: f.name, size: 48),
              const SizedBox(width: Ld.space3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(f.name, style: LdType.rowTitle.copyWith(color: c.text)),
                  Text(theyOwe ? '$first owes you' : 'You owe $first',
                      style: LdType.caption.copyWith(color: theyOwe ? c.get : c.owe)),
                ]),
              ),
              AmountText(
                owed,
                style: LdType.figure,
                direction: theyOwe ? MoneyDirection.get : MoneyDirection.owe,
                showSign: true,
                colorAmount: true,
              ),
            ]),
            const SizedBox(height: Ld.space5),
            Text('Amount', style: LdType.label.copyWith(color: c.textSecondary)),
            const SizedBox(height: Ld.space2),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                LengthLimitingTextInputFormatter(16),
              ],
              style: LdType.figure.copyWith(color: c.text),
              cursorColor: c.brand,
              decoration: InputDecoration(
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space1),
                  child: Text(fmt.symbol, style: LdType.figure.copyWith(color: c.textSecondary)),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                hintText: '0',
                hintStyle: LdType.figure.copyWith(color: c.textTertiary),
                filled: true,
                fillColor: c.surface3,
                contentPadding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space4),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(Ld.radiusChip), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Ld.radiusChip),
                  borderSide: error == null ? BorderSide.none : BorderSide(color: c.danger, width: 2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Ld.radiusChip),
                  borderSide: BorderSide(color: error == null ? c.brand : c.danger, width: 2),
                ),
              ),
            ),
            const SizedBox(height: Ld.space2),
            if (error != null)
              Row(children: <Widget>[
                Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
                const SizedBox(width: Ld.space1),
                Expanded(
                  child: Semantics(liveRegion: true, child: Text(error, style: LdType.caption.copyWith(color: c.danger))),
                ),
              ])
            else if (part != null)
              Row(children: <Widget>[
                Expanded(
                  child: Text(theyOwe ? 'Received from $first' : 'Paid to $first',
                      style: LdType.caption.copyWith(color: c.textSecondary)),
                ),
                if (left!.isZero)
                  Text('All settled', style: LdType.caption.copyWith(color: c.textSecondary))
                else ...<Widget>[
                  Text(theyOwe ? '$first will still owe ' : "You'll still owe ",
                      style: LdType.caption.copyWith(color: c.textSecondary)),
                  AmountText(left, style: LdType.caption.copyWith(fontWeight: FontWeight.w600)),
                ],
              ])
            else
              Text(
                theyOwe
                    ? "Type what $first paid back, if it's only part of it"
                    : "Type what you paid $first, if it's only part of it",
                style: LdType.caption.copyWith(color: c.textSecondary),
              ),
            const SizedBox(height: Ld.space5),
            if (part != null) ...<Widget>[
              PrimaryButton(
                label: editing
                    ? 'Save ${fmt.format(part)}'
                    : (theyOwe ? 'Settle ${fmt.format(part)}' : 'Paid back ${fmt.format(part)}'),
                busy: _busy,
                done: _done,
                onDone: _close,
                onPressed: () => _save(f, part!, before),
              ),
              if (part < owed) ...<Widget>[
                _Or(color: c.textTertiary),
                SecondaryButton(
                  label: fullLabel,
                  icon: Icons.done_all_rounded,
                  onPressed: _busy ? null : () => _save(f, owed, before),
                ),
              ],
            ] else ...<Widget>[
              _Or(color: c.textTertiary),
              PrimaryButton(
                label: fullLabel,
                icon: Icons.done_all_rounded,
                busy: _busy,
                done: _done,
                onDone: _close,
                onPressed: owed.isZero || error != null ? null : () => _save(f, owed, before),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Or extends StatelessWidget {
  const _Or({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Ld.space2),
      child: Text('or', textAlign: TextAlign.center, style: LdType.caption.copyWith(color: color)),
    );
  }
}
