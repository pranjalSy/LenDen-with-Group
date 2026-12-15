import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';

/// Settings tab. For now: Appearance (theme) and Money (number format,
/// currency), which already change the whole app. Phase 6 adds the rest.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    final n = ref.read(appSettingsProvider.notifier);
    final f = ref.watch(moneyFormatterProvider);
    const themeNames = <ThemeMode, String>{ThemeMode.system: 'System', ThemeMode.light: 'Light', ThemeMode.dark: 'Dark'};
    return ScreenScaffold(
      title: 'Settings',
      children: <Widget>[
        const _Section('Appearance'),
        LdCard(
          child: Column(children: <Widget>[
            _Row(
              icon: Icons.contrast_rounded,
              label: 'Theme',
              value: themeNames[s.themeMode]!,
              onTap: () => n.setThemeMode(switch (s.themeMode) {
                ThemeMode.system => ThemeMode.light,
                ThemeMode.light => ThemeMode.dark,
                ThemeMode.dark => ThemeMode.system,
              }),
            ),
            _Row(
              icon: Icons.calendar_view_week_rounded,
              label: 'Week starts on',
              value: s.weekStartsMonday ? 'Monday' : 'Sunday',
              onTap: () => n.setWeekStartsMonday(!s.weekStartsMonday),
            ),
          ]),
        ),
        const _Section('Money'),
        LdCard(
          child: Column(children: <Widget>[
            _Row(
              icon: Icons.currency_rupee_rounded,
              label: 'Currency',
              value: '${f.symbol} ${s.currencyCode}',
              onTap: () {
                final i = kCurrencies.indexOf(s.currencyCode);
                n.setCurrency(kCurrencies[(i + 1) % kCurrencies.length]);
              },
            ),
            _Row(
              icon: Icons.format_list_numbered_rounded,
              label: 'Number format',
              value: f.number(const Money.units(100000)),
              onTap: () => n.setNumberStyle(
                s.numberStyle == NumberStyle.indian ? NumberStyle.international : NumberStyle.indian,
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space2),
        child: Text(title, style: LdType.label.copyWith(color: context.ld.textSecondary)),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, required this.onTap});

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space2),
          child: Row(children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: c.text),
            ),
            const SizedBox(width: Ld.space3),
            Expanded(child: Text(label, style: LdType.rowTitle.copyWith(color: c.text))),
            Text(value, style: LdType.body.copyWith(color: c.textSecondary, fontSize: 14)),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textSecondary),
          ]),
        ),
      ),
    );
  }
}
