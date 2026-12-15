import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/dates.dart';
import '../../../core/period.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../logic/lenden_providers.dart';

/// The period calendar (PRD "Customisable calendar"): opened from the
/// period pill on Home and on a friend's ledger. Returns the new period,
/// or null if closed. [personId] limits the dots to that friend's entries.
Future<Period?> showPeriodSheet(
  BuildContext context, {
  required Period current,
  required DateTime now,
  String? personId,
}) {
  return showModalBottomSheet<Period>(
    context: context,
    // Over the tab bar, not under it.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.ld.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) => PeriodSheet(current: current, now: now, personId: personId),
  );
}

class PeriodSheet extends ConsumerStatefulWidget {
  const PeriodSheet({super.key, required this.current, required this.now, this.personId});

  final Period current;
  final DateTime now;
  final String? personId;

  @override
  ConsumerState<PeriodSheet> createState() => _PeriodSheetState();
}

class _PeriodSheetState extends ConsumerState<PeriodSheet> {
  late bool _range = !widget.current.isMonths;
  late int _year = widget.current.from.year;
  late DateTime? _month = widget.current.isMonths && widget.current.count == 1 ? widget.current.from : null;
  late DateTime _shown = LdDates.month(widget.current.isMonths ? widget.now : widget.current.to);
  late DateTime? _start = widget.current.isMonths ? null : widget.current.from;
  late DateTime? _end = widget.current.isMonths ? null : widget.current.to;

  DateTime get _today => LdDates.day(widget.now);

  Set<String> _dates(int year) =>
      ref.watch(entryDatesProvider((year: year, personId: widget.personId))).value ?? const <String>{};

  List<(String, Period)> get _chips {
    final m = LdDates.month(widget.now);
    return <(String, Period)>[
      ('This month', Period.month(m)),
      ('Last month', Period.month(DateTime(m.year, m.month - 1))),
      ('Last 3 months', Period.months(DateTime(m.year, m.month - 2), 3)),
      ('This year', Period.months(DateTime(m.year), 12)),
    ];
  }

  void _tapDay(DateTime d) => setState(() {
        if (_start == null || _end != null) {
          _start = d;
          _end = null;
        } else {
          final first = _start!;
          _start = d.isBefore(first) ? d : first;
          _end = d.isBefore(first) ? first : d;
        }
      });

  Period? get _result {
    if (_range) return _start == null ? null : Period.days(_start!, _end ?? _start!);
    return _month == null ? null : Period.month(_month!);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final result = _result;
    String button;
    if (result == null) {
      button = _range ? 'Pick the first day' : 'Pick a month';
    } else if (_range) {
      button = 'Show ${result.label()} · ${result.days} ${result.days == 1 ? 'day' : 'days'}';
    } else {
      button = 'Show ${result.label()}';
    }

    return SingleChildScrollView(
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
              child: Semantics(header: true, child: Text('Show', style: LdType.headline.copyWith(color: c.text))),
            ),
            LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.pop(context)),
          ]),
          const SizedBox(height: Ld.space3),
          _ModeSwitch(range: _range, onChanged: (r) => setState(() => _range = r)),
          const SizedBox(height: Ld.space3),
          Wrap(spacing: Ld.space2, runSpacing: Ld.space2, children: <Widget>[
            for (final (label, p) in _chips)
              _Chip(label: label, on: p == widget.current, onTap: () => Navigator.pop(context, p)),
          ]),
          const SizedBox(height: Ld.space4),
          if (_range) ..._rangePicker(c) else ..._monthPicker(c),
          const SizedBox(height: Ld.space4),
          PrimaryButton(label: button, onPressed: result == null ? null : () => Navigator.pop(context, result)),
        ],
      ),
    );
  }

  List<Widget> _monthPicker(LdColors c) {
    final dates = _dates(_year);
    final withEntries = <int>{for (final d in dates) int.parse(d.substring(5, 7))};
    return <Widget>[
      _Bar(
        title: '$_year',
        prevLabel: 'Previous year',
        nextLabel: 'Next year',
        onPrev: () => setState(() => _year--),
        onNext: _year < _today.year ? () => setState(() => _year++) : null,
      ),
      const SizedBox(height: Ld.space2),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: Ld.space2,
        crossAxisSpacing: Ld.space2,
        childAspectRatio: 2.2,
        children: <Widget>[
          for (var m = 1; m <= 12; m++)
            _Cell(
              label: DateFormat('MMM').format(DateTime(_year, m)),
              semantic: DateFormat('MMMM y').format(DateTime(_year, m)) + (withEntries.contains(m) ? ', has entries' : ''),
              on: _month != null && _month!.year == _year && _month!.month == m,
              enabled: !DateTime(_year, m).isAfter(_today),
              dot: withEntries.contains(m),
              shape: _CellShape.chip,
              onTap: () => setState(() => _month = DateTime(_year, m)),
            ),
        ],
      ),
    ];
  }

  List<Widget> _rangePicker(LdColors c) {
    final dates = _dates(_shown.year);
    final mondayFirst = ref.watch(appSettingsProvider).weekStartsMonday;
    final lead = LdDates.leadBlanks(_shown, mondayFirst: mondayFirst);
    final count = DateTime(_shown.year, _shown.month + 1, 0).day;
    final canNext = DateTime(_shown.year, _shown.month + 1).isBefore(DateTime(_today.year, _today.month + 1));
    return <Widget>[
      _Bar(
        title: DateFormat('MMMM y').format(_shown),
        prevLabel: 'Previous month',
        nextLabel: 'Next month',
        onPrev: () => setState(() => _shown = DateTime(_shown.year, _shown.month - 1)),
        onNext: canNext ? () => setState(() => _shown = DateTime(_shown.year, _shown.month + 1)) : null,
      ),
      const SizedBox(height: Ld.space2),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1,
        children: <Widget>[
          for (final w in LdDates.weekLetters(mondayFirst: mondayFirst))
            Center(child: Text(w, style: LdType.micro.copyWith(color: c.textTertiary))),
          for (var i = 0; i < lead; i++) const SizedBox.shrink(),
          for (var d = 1; d <= count; d++)
            Builder(builder: (context) {
              final day = DateTime(_shown.year, _shown.month, d);
              final end = _end ?? _start;
              final edge = day == _start || day == _end;
              final inside = _start != null && end != null && day.isAfter(_start!) && day.isBefore(end);
              final has = dates.contains(LdDates.toDb(day));
              return _Cell(
                label: '$d',
                semantic: DateFormat('EEEE, d MMMM y').format(day) + (has ? ', has entries' : ''),
                on: edge,
                tint: inside,
                ring: day == _today,
                enabled: !day.isAfter(_today),
                dot: has,
                shape: _CellShape.circle,
                onTap: () => _tapDay(day),
              );
            }),
        ],
      ),
      const SizedBox(height: Ld.space2),
      Text(
        _start == null || _end != null ? 'Pick the first day, then the last.' : 'Now pick the last day.',
        textAlign: TextAlign.center,
        style: LdType.caption.copyWith(color: c.textSecondary),
      ),
    ];
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.range, required this.onChanged});

  final bool range;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    Widget part(String label, bool on, bool value) => Expanded(
          child: Semantics(
            button: true,
            selected: on,
            inMutuallyExclusiveGroup: true,
            label: label,
            onTap: () => onChanged(value),
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onChanged(value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(Ld.radiusFull),
                ),
                child: Text(label, style: LdType.label.copyWith(color: on ? c.text : c.textSecondary)),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(Ld.radiusFull)),
      child: Row(children: <Widget>[part('Month', !range, false), part('Custom range', range, true)]),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.title, required this.prevLabel, required this.nextLabel, required this.onPrev, this.onNext});

  final String title;
  final String prevLabel;
  final String nextLabel;
  final VoidCallback onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Row(children: <Widget>[
      LdIconButton(icon: Icons.chevron_left_rounded, label: prevLabel, onTap: onPrev),
      Expanded(child: Text(title, textAlign: TextAlign.center, style: LdType.headline.copyWith(color: c.text))),
      LdIconButton(icon: Icons.chevron_right_rounded, label: nextLabel, onTap: onNext),
    ]);
  }
}

enum _CellShape { chip, circle }

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.semantic,
    required this.on,
    required this.enabled,
    required this.dot,
    required this.shape,
    required this.onTap,
    this.tint = false,
    this.ring = false,
  });

  final String label;
  final String semantic;
  final bool on;
  final bool enabled;
  final bool dot;
  final _CellShape shape;
  final VoidCallback onTap;
  final bool tint;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final fg = on ? c.onBrand : (enabled ? c.text : c.textTertiary.withValues(alpha: 0.5));
    final bg = on ? c.brand : (tint ? c.brandTint : (shape == _CellShape.chip ? c.surface3 : null));
    final circle = shape == _CellShape.circle;
    return Semantics(
      button: true,
      selected: on,
      enabled: enabled,
      label: semantic,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: Center(
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: circle ? const CircleBorder() : null,
          borderRadius: circle ? null : BorderRadius.circular(Ld.radiusChip),
          child: Container(
            width: circle ? 40 : double.infinity,
            height: circle ? 40 : double.infinity,
            decoration: BoxDecoration(
              color: bg,
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circle ? null : BorderRadius.circular(Ld.radiusChip),
              border: ring && !on ? Border.all(color: c.brand, width: 2) : null,
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              Text(label,
                  style: LdType.label.copyWith(
                    color: fg,
                    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                  )),
              const SizedBox(height: 2),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dot ? (on ? c.onBrand : c.brand) : Colors.transparent,
                ),
              ),
            ]),
          ),
        ),
      ),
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
