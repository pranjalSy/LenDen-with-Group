import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';

/// Which way money moves, which decides colour and sign.
enum MoneyDirection { get, owe, neutral }

/// An amount in LenDen style: tabular figures, the symbol smaller and in
/// `text-secondary` for big sizes, and an optional coloured + / − sign.
class AmountText extends ConsumerWidget {
  const AmountText(
    this.money, {
    super.key,
    this.style = LdType.amount,
    this.direction = MoneyDirection.neutral,
    this.showSign = false,
    this.colorAmount = false,
    this.smallSymbol = false,
  });

  final Money money;
  final TextStyle style;
  final MoneyDirection direction;

  /// Adds + (get) or − (owe) in the direction colour.
  final bool showSign;

  /// Colours the whole amount (rows); otherwise only the sign is coloured (hero).
  final bool colorAmount;

  /// Sets the symbol at 60% size in `text-secondary` (hero and figures).
  final bool smallSymbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final f = ref.watch(moneyFormatterProvider);
    final dirColor = switch (direction) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      MoneyDirection.neutral => c.text,
    };
    final base = style.copyWith(color: colorAmount ? dirColor : c.text);
    final sign = !showSign || direction == MoneyDirection.neutral || money.isZero
        ? ''
        : (direction == MoneyDirection.get ? '+' : '−');
    // Screen readers hear "minus" only when the − sign is actually shown.
    final label = '${sign == '−' ? 'minus ' : ''}${f.format(money)}';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            if (sign.isNotEmpty) TextSpan(text: sign, style: base.copyWith(color: dirColor)),
            TextSpan(
              text: f.symbol,
              style: smallSymbol
                  ? base.copyWith(fontSize: (base.fontSize ?? 16) * 0.6, color: c.textSecondary, fontWeight: FontWeight.w500)
                  : base,
            ),
            TextSpan(text: f.number(money), style: base),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}
