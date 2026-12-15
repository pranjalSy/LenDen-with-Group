import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../core/theme/app_theme.dart';
import 'ld_card.dart';
import 'step_frame.dart';

/// Opens the date sheet (screens 13 and 13b) and returns the picked day,
/// or null if closed. Days after [now] can't be picked.
Future<DateTime?> showDateSheet(
  BuildContext context, {
  required DateTime initial,
  DateTime? now,
  bool mondayFirst = true,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.ld.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) => DateSheet(initial: initial, now: now ?? DateTime.now(), mondayFirst: mondayFirst),
  );
}

class DateSheet extends StatefulWidget {
  const DateSheet({super.key, required this.initial, required this.now, this.mondayFirst = true});

  final DateTime initial;
  final DateTime now;
  final bool mondayFirst;

  @override
  State<DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<DateSheet> {
  late DateTime _picked = LdDates.day(widget.initial);
  late DateTime _month = LdDates.month(widget.initial);
  late int _year = widget.initial.year;
  bool _months = false;

  DateTime get _today => LdDates.day(widget.now);

  bool _monthAllowed(int year, int month) => DateTime(year, month).isBefore(DateTime(_today.year, _today.month + 1));

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final yesterday = _today.subtract(const Duration(days: 1));
    return Padding(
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
              child: Semantics(header: true, child: Text('Date', style: LdType.headline.copyWith(color: c.text))),
            ),
            LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.pop(context)),
          ]),
          const SizedBox(height: Ld.space3),
          if (!_months) ...<Widget>[
            Row(children: <Widget>[
              _Chip(label: 'Today', on: _picked == _today, onTap: () => Navigator.pop(context, _today)),
              const SizedBox(width: Ld.space2),
              _Chip(label: 'Yesterday', on: _picked == yesterday, onTap: () => Navigator.pop(context, yesterday)),
            ]),
            const SizedBox(height: Ld.space3),
          ],
          _bar(c),
          const SizedBox(height: Ld.space2),
          if (_months) _monthGrid(c) else _dayGrid(c),
          const SizedBox(height: Ld.space4),
          if (_months)
            Text('Pick a month, then the day.',
                textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.textSecondary))
          else
            PrimaryButton(
              label: 'Set ${DateFormat('EEEE, d MMM').format(_picked)}',
              onPressed: () => Navigator.pop(context, _picked),
            ),
        ],
      ),
    );
  }

  Widget _bar(LdColors c) {
    final canNext = _months ? _year < _today.year : _monthAllowed(_month.year, _month.month + 1);
    void prev() => setState(() => _months ? _year-- : _month = DateTime(_month.year, _month.month - 1));
    void next() => setState(() => _months ? _year++ : _month = DateTime(_month.year, _month.month + 1));
    return Row(children: <Widget>[
      LdIconButton(icon: Icons.chevron_left_rounded, label: _months ? 'Previous year' : 'Previous month', onTap: prev),
      Expanded(
        child: Center(
          child: Semantics(
            button: true,
            label: _months ? '$_year, show days' : '${DateFormat('MMMM y').format(_month)}, pick a month',
            onTap: _toggle,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(Ld.radiusFull),
              onTap: _toggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Ld.space3, vertical: Ld.space2),
                child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Text(_months ? '$_year' : DateFormat('MMMM y').format(_month),
                      style: LdType.headline.copyWith(color: c.text)),
                  const SizedBox(width: 4),
                  Icon(_months ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.textSecondary),
                ]),
              ),
            ),
          ),
        ),
      ),
      LdIconButton(
        icon: Icons.chevron_right_rounded,
        label: _months ? 'Next year' : 'Next month',
        onTap: canNext ? next : null,
      ),
    ]);
  }

  void _toggle() => setState(() {
        _months = !_months;
        _year = _month.year;
      });

  Widget _dayGrid(LdColors c) {
    final lead = LdDates.leadBlanks(_month, mondayFirst: widget.mondayFirst);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = <Widget>[
      for (final w in LdDates.weekLetters(mondayFirst: widget.mondayFirst))
        Center(child: Text(w, style: LdType.micro.copyWith(color: c.textTertiary))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= days; d++) _day(c, DateTime(_month.year, _month.month, d)),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.1,
      children: cells,
    );
  }

  Widget _day(LdColors c, DateTime d) {
    final future = d.isAfter(_today);
    final sel = d == _picked;
    final today = d == _today;
    return Semantics(
      button: true,
      selected: sel,
      enabled: !future,
      label: DateFormat('EEEE, d MMMM y').format(d),
      onTap: future ? null : () => setState(() => _picked = d),
      excludeSemantics: true,
      child: Center(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: future ? null : () => setState(() => _picked = d),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sel ? c.brand : null,
              border: today && !sel ? Border.all(color: c.brand, width: 2) : null,
            ),
            child: Text(
              '${d.day}',
              style: LdType.label.copyWith(
                color: sel ? c.onBrand : (future ? c.textTertiary.withValues(alpha: 0.5) : c.text),
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthGrid(LdColors c) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Ld.space2,
      crossAxisSpacing: Ld.space2,
      childAspectRatio: 2.4,
      children: <Widget>[
        for (var m = 1; m <= 12; m++)
          Builder(builder: (context) {
            final ok = _monthAllowed(_year, m);
            final on = _month.year == _year && _month.month == m;
            void pick() => setState(() {
                  _month = DateTime(_year, m);
                  _months = false;
                });
            return Semantics(
              button: true,
              selected: on,
              enabled: ok,
              label: DateFormat('MMMM y').format(DateTime(_year, m)),
              onTap: ok ? pick : null,
              excludeSemantics: true,
              child: Material(
                color: on ? c.brand : c.surface3,
                borderRadius: BorderRadius.circular(Ld.radiusChip),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Ld.radiusChip),
                  onTap: ok ? pick : null,
                  child: Center(
                    child: Text(
                      DateFormat('MMM').format(DateTime(_year, m)),
                      style: LdType.label.copyWith(
                        color: on ? c.onBrand : (ok ? c.text : c.textTertiary.withValues(alpha: 0.5)),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: on ? c.brandTint : c.surface3,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space2),
            child: Text(label, style: LdType.label.copyWith(color: on ? c.brand : c.text)),
          ),
        ),
      ),
    );
  }
}
