import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/feel.dart';
import '../../core/dates.dart';
import '../../core/money/money.dart';
import '../../core/period.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../features/lenden/data/lenden_repository.dart';
import '../../features/lenden/logic/lenden_providers.dart';
import 'amount_text.dart';
import 'ld_card.dart';
import 'entry_motion.dart';
import 'press_scale.dart';
import 'rise_in.dart';
import 'swipe_actions.dart';
import 'amount_slot.dart';

/// A round avatar with a friend's initials.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.size = 40});

  final String name;
  final double size;

  static final RegExp _spaces = RegExp(r'\s+');
  static final RegExp _punctuation = RegExp(r'\p{P}', unicode: true);

  static String initials(String name) {
    // Punctuation is dropped first: "Sunny (Rajkot)" gives "SR", not "S(".
    final parts = name
        .trim()
        .split(_spaces)
        .map((p) => p.replaceAll(_punctuation, ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts.last.characters.first : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
        child: Text(
          initials(name),
          style: LdType.label.copyWith(color: c.brand, fontSize: size * 0.36, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// The period pill ("December 2026") with previous / next arrows. Tapping
/// the pill opens the calendar; next is off once it would reach the future.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.period, required this.now, required this.onChanged, required this.onOpen});

  final Period period;
  final DateTime now;
  final ValueChanged<Period> onChanged;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Row(
      children: <Widget>[
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              container: true,
              button: true,
              label: '${period.label()}, change period',
              onTap: onOpen,
              excludeSemantics: true,
              child: Material(
                color: c.surface3,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Ld.space4, Ld.space2, Ld.space3, Ld.space2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            period.label(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: LdType.headline.copyWith(color: c.text),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.expand_more_rounded, size: 22, color: c.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Ld.space2),
        LdIconButton(
          icon: Icons.chevron_left_rounded,
          label: 'Previous period',
          onTap: () => onChanged(period.shift(-1)),
        ),
        const SizedBox(width: Ld.space2),
        LdIconButton(
          icon: Icons.chevron_right_rounded,
          label: 'Next period',
          onTap: period.canNext(now) ? () => onChanged(period.shift(1)) : null,
        ),
      ],
    );
  }
}

/// The period bar and its summary, as one area you can swipe sideways to
/// change the period (PRD Feature 6). Entry tiles below keep their own swipe.
class PeriodHeader extends StatelessWidget {
  const PeriodHeader({
    super.key,
    required this.period,
    required this.now,
    required this.items,
    required this.onChanged,
    required this.onOpen,
  });

  final Period period;
  final DateTime now;
  final List<EntryItem> items;
  final ValueChanged<Period> onChanged;
  final VoidCallback onOpen;

  void _swipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v > 300) {
      Feel.tick();
      onChanged(period.shift(-1));
    } else if (v < -300 && period.canNext(now)) {
      Feel.tick();
      onChanged(period.shift(1));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: _swipe,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PeriodBar(period: period, now: now, onChanged: onChanged, onOpen: onOpen),
          const SizedBox(height: Ld.space3),
          MonthSummary(items: items, label: period.summaryLabel(now)),
        ],
      ),
    );
  }
}

/// "This month · You gave ₹X · You took ₹Y".
class MonthSummary extends StatelessWidget {
  const MonthSummary({super.key, required this.items, this.label = 'This month'});

  final List<EntryItem> items;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final s = sumEntries(items);
    Widget part(String word, Color color, Money m, MoneyDirection d) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(word, style: LdType.caption.copyWith(color: color)),
        // Big amounts with large text shrink to fit rather than overflow.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(m, style: LdType.caption, direction: d, colorAmount: true),
          ),
        ),
      ],
    );
    // Wraps to a second line when amounts or the font size get big. Its own
    // node, so screen readers don't merge it into the period pill.
    return Semantics(
      container: true,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Ld.space3,
        runSpacing: Ld.space1,
        children: <Widget>[
          Text(label, style: LdType.caption.copyWith(color: c.textSecondary)),
          Wrap(
            spacing: Ld.space3,
            runSpacing: Ld.space1,
            children: <Widget>[
              part('You gave ', c.get, s.gave, MoneyDirection.get),
              part('You took ', c.owe, s.took, MoneyDirection.owe),
            ],
          ),
        ],
      ),
    );
  }
}

/// Day headers and entry tiles, newest day first, to spread into a
/// [ListView]'s children. As separate children only the tiles near the screen
/// are built and laid out, so a month with hundreds of entries stays fast.
/// With both [onEdit] and [onDelete], tiles swipe right to left for them.
/// [motion] is the screen's state, which moves them (see [EntryMotion]).
List<Widget> entryDayTiles({
  required EntryMotion motion,
  required DateTime now,
  ValueChanged<EntryItem>? onTap,
  ValueChanged<EntryItem>? onEdit,
  ValueChanged<EntryItem>? onDelete,
}) {
  final days = <String, List<EntryItem>>{};
  for (final e in motion.drawnEntries) {
    (days[e.row.date] ??= <EntryItem>[]).add(e);
  }
  Widget tile(EntryItem e) => EntryTile(item: e, onTap: onTap == null ? null : () => onTap(e));
  return <Widget>[
    for (final day in days.entries) ...<Widget>[
      motion.placing(
        day.value,
        key: ValueKey<String>('day-${day.key}'),
        child: motion.sliding(
          _DayHeader(
            label: LdDates.dayLabel(LdDates.fromDb(day.key), now),
            items: day.value.every(motion.isClosing)
                ? day.value
                : day.value.where((e) => !motion.isClosing(e)).toList(),
          ),
        ),
      ),
      for (final e in day.value)
        motion.placing(
          <EntryItem>[e],
          key: ValueKey<String>('entry-${e.id}'),
          child: motion.sliding(
            Padding(
              padding: const EdgeInsets.only(bottom: Ld.spaceTile),
              child: RiseIn(
                child: onEdit != null && onDelete != null
                    ? SwipeActions(onEdit: () => onEdit(e), onDelete: () => onDelete(e), child: tile(e))
                    : tile(e),
              ),
            ),
          ),
        ),
    ],
  ];
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, required this.items});

  final String label;
  final List<EntryItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final normal = items.where((e) => !e.row.isSettlement);
    final net = normal.fold(Money.zero, (sum, e) => sum + e.signed);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space4, Ld.space1, Ld.space2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              container: true,
              header: true,
              child: Text(label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.label.copyWith(color: c.textSecondary)),
            ),
          ),
          const SizedBox(width: Ld.space2),
          if (normal.isEmpty)
            Text('Settled', style: LdType.caption.copyWith(color: c.textSecondary))
          else
            AmountSlot(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: AmountText(
                  net.abs(),
                  style: LdType.caption,
                  direction: net.isNegative
                      ? MoneyDirection.owe
                      : (net.isZero ? MoneyDirection.neutral : MoneyDirection.get),
                  showSign: true,
                  colorAmount: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One entry: a direction badge, the friend's name, its title, the amount.
///
/// The tile shows only the name ("Asha"); direction is in the arrow, colour
/// and sign. Screen readers still hear the whole [headline].
class EntryTile extends ConsumerWidget {
  const EntryTile({super.key, required this.item, this.onTap});

  final EntryItem item;
  final VoidCallback? onTap;

  /// "You gave Rahul": first names. Spoken by screen readers and used by the
  /// group screen's settlement rows; the tile itself shows [personName].
  static String headline(EntryItem e) {
    final n = e.personName.split(' ').first;
    if (e.row.isSettlement) {
      return e.type == EntryType.took ? '$n paid you back' : 'You paid $n back';
    }
    return e.type == EntryType.gave ? 'You gave $n' : 'You took from $n';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final f = ref.watch(moneyFormatterProvider);
    final e = item;
    final settle = e.row.isSettlement;
    final dir = settle ? MoneyDirection.neutral : (e.type == EntryType.gave ? MoneyDirection.get : MoneyDirection.owe);
    final color = switch (dir) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      MoneyDirection.neutral => c.textSecondary,
    };
    final sub = e.row.title ?? e.billNote ?? e.row.note;
    final tag = settle ? 'Settlement' : (e.row.billId != null ? 'Bill' : null);
    final label = <String>[
      headline(e),
      ?sub,
      ?tag,
      '${dir == MoneyDirection.owe ? 'minus ' : ''}${f.format(e.amount)}',
    ].join(', ');

    return Semantics(
      container: true,
      button: onTap != null,
      label: label,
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Ld.sizeRow),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                    child: Icon(
                      settle
                          ? Icons.check_rounded
                          : (e.type == EntryType.gave ? Icons.south_west_rounded : Icons.north_east_rounded),
                      size: 20,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: Ld.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          e.personName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LdType.rowTitle.copyWith(color: c.text),
                        ),
                        if (sub != null || tag != null)
                          Row(
                            children: <Widget>[
                              if (sub != null)
                                Flexible(
                                  child: Text(
                                    sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: LdType.caption.copyWith(color: c.textSecondary),
                                  ),
                                ),
                              if (sub != null && tag != null)
                                Text(' · ', style: LdType.caption.copyWith(color: c.textSecondary)),
                              if (tag != null) Flexible(child: _Tag(tag)),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Ld.space3),
                  AmountSlot(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: AmountText(
                        e.amount,
                        style: LdType.amount,
                        direction: dir,
                        showSign: !settle,
                        colorAmount: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(6)),
      child: Text(text,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.micro.copyWith(color: c.textSecondary)),
    );
  }
}
