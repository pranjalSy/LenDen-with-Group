import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/feel.dart';
import '../../core/money/money.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';

/// Which way money moves, which decides colour and sign.
enum MoneyDirection { get, owe, neutral }

/// An amount in LenDen style: tabular figures, the symbol smaller and in
/// `text-secondary` for big sizes, and an optional coloured + / − sign.
class AmountText extends ConsumerStatefulWidget {
  const AmountText(
    this.money, {
    super.key,
    this.style = LdType.amount,
    this.direction = MoneyDirection.neutral,
    this.showSign = false,
    this.colorAmount = false,
    this.smallSymbol = false,
    this.roll = false,
    this.arrive,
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

  /// When the amount changes, each digit that changed rolls to its new value
  /// like an odometer: up when the amount grows, down when it shrinks. For
  /// totals that stay on screen (Home, a friend, a group), not for list rows,
  /// whose widgets get reused for other entries.
  final bool roll;

  /// The first time an amount is seen (Home, after unlocking): false keeps its
  /// place empty, and once it turns true the digits roll in from below, one
  /// after another. Null shows it at once.
  final bool? arrive;

  /// How long one digit takes to roll.
  static const Duration rollDuration = Duration(milliseconds: 280);

  /// How long all digits take to [arrive].
  static const Duration arriveDuration = Duration(milliseconds: 760);

  @override
  ConsumerState<AmountText> createState() => _AmountTextState();
}

class _AmountTextState extends ConsumerState<AmountText> with SingleTickerProviderStateMixin {
  /// What a rolling amount shows, and what it rolls from. While its page is
  /// covered (a form on top) a change waits in [widget.money] and rolls once
  /// the page is seen again; otherwise it would roll unseen behind the form.
  late Money _shown = widget.money;
  Money _from = Money.zero;

  /// 0 → 1 while the digits roll; idle otherwise, when the amount is one
  /// plain text run (the same spacing as everywhere else).
  // Made in initState, not lazily: a lazy one would first be created in
  // dispose() for an amount that never rolled, when TickerMode can no
  // longer be looked up.
  late final AnimationController _roll;

  /// Still waiting for [AmountText.arrive]; then, while the digits come in.
  late bool _hidden = widget.arrive != null;
  bool _arriving = false;

  @override
  void initState() {
    super.initState();
    _roll = AnimationController(vsync: this, duration: AmountText.rollDuration);
  }

  void _maybeArrive() {
    if (!_hidden || widget.arrive != true) return;
    _hidden = false;
    _shown = widget.money;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _arriving = true;
    _roll.duration = AmountText.arriveDuration;
    _roll.forward(from: 0).whenComplete(() {
      if (!mounted || !_arriving) return;
      _endArrival();
      // The big one coming to rest can be felt, softly.
      if (widget.style.fontSize == LdType.hero.fontSize) Feel.tick();
    });
  }

  void _endArrival() {
    _arriving = false;
    _roll.duration = AmountText.rollDuration;
  }

  /// This page's route and the routes that hold it in outer navigators (Home
  /// sits in a tab navigator; forms open on the root one as full-screen
  /// dialogs). The page is seen only while every one of them is on top.
  List<ModalRoute<Object?>> _routes = const <ModalRoute<Object?>>[];
  Listenable? _nav;
  Timer? _reveal;

  bool get _visible => TickerMode.valuesOf(context).enabled && _routes.every((r) => r.isCurrent);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeArrive();
    if (!widget.roll) return;
    _findRoutes();
    // Told of every push and pop, so a change that waited behind a form rolls
    // when the form closes.
    final nav = GoRouter.maybeOf(context)?.routerDelegate;
    if (nav != _nav) {
      _nav?.removeListener(_maybeReveal);
      _nav = nav?..addListener(_maybeReveal);
    }
    _maybeReveal();
  }

  void _findRoutes() {
    final found = <ModalRoute<Object?>>[];
    var ctx = context;
    while (true) {
      final route = ModalRoute.of(ctx);
      if (route == null || found.contains(route)) break;
      found.add(route);
      // Step out to the navigator that holds this one. Not Navigator.maybeOf:
      // given a navigator's own context it returns that same navigator, and
      // the walk would never end.
      final outer = ctx.findAncestorStateOfType<NavigatorState>();
      if (outer == null) break;
      ctx = outer.context;
    }
    _routes = found;
  }

  @override
  void didUpdateWidget(AmountText old) {
    super.didUpdateWidget(old);
    _maybeArrive();
    if (!widget.roll || _hidden) {
      _shown = widget.money;
    } else {
      _maybeReveal();
    }
  }

  /// Rolls to [widget.money] when it differs from what is shown and the page
  /// is seen; after a short beat, so a page coming back from behind a form
  /// has faded in first.
  void _maybeReveal() {
    if (!mounted || !widget.roll || _hidden || widget.money == _shown) return;
    _findRoutes();
    if (!_visible) return;
    final wait = _routes.length > 1 || _reveal != null ? const Duration(milliseconds: 260) : Duration.zero;
    _reveal?.cancel();
    _reveal = Timer(wait, () {
      _reveal = null;
      if (!mounted || widget.money == _shown || !_visible) return;
      setState(() {
        _from = _shown;
        _shown = widget.money;
        _endArrival();
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _roll.value = 1;
      } else {
        _roll.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _reveal?.cancel();
    _nav?.removeListener(_maybeReveal);
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final f = ref.watch(moneyFormatterProvider);
    final w = widget;
    final dirColor = switch (w.direction) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      MoneyDirection.neutral => c.text,
    };
    final base = w.style.copyWith(color: w.colorAmount ? dirColor : c.text);
    final sign = !w.showSign || w.direction == MoneyDirection.neutral || w.money.isZero
        ? ''
        : (w.direction == MoneyDirection.get ? '+' : '−');
    final symbolStyle = w.smallSymbol
        ? base.copyWith(fontSize: (base.fontSize ?? 16) * 0.6, color: c.textSecondary, fontWeight: FontWeight.w500)
        : base;
    final money = w.roll ? _shown : w.money;
    // Screen readers hear "minus" only when the − sign is actually shown.
    final label = '${sign == '−' ? 'minus ' : ''}${f.format(money)}';

    Widget plain(Money m) => Text.rich(
      TextSpan(
        children: <InlineSpan>[
          if (sign.isNotEmpty) TextSpan(text: sign, style: base.copyWith(color: dirColor)),
          TextSpan(text: f.symbol, style: symbolStyle),
          TextSpan(text: f.number(m), style: base),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    );

    final Widget body = !w.roll
        ? plain(money)
        : AnimatedBuilder(
            animation: _roll,
            builder: (context, _) {
              // At rest: one text run, so the digits keep the font's own spacing.
              if (_hidden) return Opacity(opacity: 0, child: plain(money));
              if (!_roll.isAnimating) return plain(money);
              return _Rolling(
                sign: sign,
                signStyle: base.copyWith(color: dirColor),
                symbol: f.symbol,
                symbolStyle: symbolStyle,
                from: _arriving ? '' : f.number(_from),
                to: f.number(_shown),
                style: base,
                up: _arriving || _shown.compareTo(_from) >= 0,
                t: _roll.value,
                oneByOne: _arriving,
              );
            },
          );
    return Semantics(label: label, excludeSemantics: true, child: body);
  }
}

/// The amount mid-roll: digits that changed slide out and in, clipped to the
/// line; the rest stand still. Places line up from the right, so units stay
/// units when the amount grows a digit (₹790 to ₹1,290).
class _Rolling extends StatelessWidget {
  const _Rolling({
    required this.sign,
    required this.signStyle,
    required this.symbol,
    required this.symbolStyle,
    required this.from,
    required this.to,
    required this.style,
    required this.up,
    required this.t,
    this.oneByOne = false,
  });

  final String sign;
  final TextStyle signStyle;
  final String symbol;
  final TextStyle symbolStyle;
  final String from;
  final String to;
  final TextStyle style;
  final bool up;
  final double t;

  /// Each digit starts a little after the one on its left.
  final bool oneByOne;

  /// How far digit [i] of [n] has come, 0 to 1.
  double _at(int i, int n) {
    if (!oneByOne) return Curves.easeOutCubic.transform(t);
    const span = 0.55;
    final start = n < 2 ? 0.0 : (1 - span) * i / (n - 1);
    return Curves.easeOutCubic.transform(((t - start) / span).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final a = from.characters.toList();
    final b = to.characters.toList();
    final n = b.length;
    final shift = up ? 1.0 : -1.0;
    Widget ch(String s) => Text(s, style: style, maxLines: 1, softWrap: false);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          if (sign.isNotEmpty) Opacity(opacity: oneByOne ? _at(0, n) : 1, child: Text(sign, style: signStyle)),
          Opacity(opacity: oneByOne ? _at(0, n) : 1, child: Text(symbol, style: symbolStyle)),
          for (var i = 0; i < n; i++)
            () {
              final j = a.length - n + i;
              final old = j >= 0 ? a[j] : null;
              if (old == b[i]) return ch(b[i]);
              final t = _at(i, n);
              return ClipRect(
                child: Stack(
                  alignment: Alignment.centerRight,
                  children: <Widget>[
                    if (old != null)
                      FractionalTranslation(
                        translation: Offset(0, -shift * 0.9 * t),
                        child: Opacity(opacity: 1 - t, child: ch(old)),
                      ),
                    FractionalTranslation(
                      translation: Offset(0, shift * 0.9 * (1 - t)),
                      child: Opacity(opacity: t, child: ch(b[i])),
                    ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}
