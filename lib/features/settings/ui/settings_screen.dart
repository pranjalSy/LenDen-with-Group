import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/grow_in_parts.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../../ads/ads.dart';
import '../../contacts/data/phone_contacts.dart';
import '../../contacts/logic/contacts_providers.dart';
import '../../import_export/ui/import_screen.dart';
import '../../import_export/ui/pdf_export.dart';
import '../../../shared/widgets/amount_slot.dart';

/// The app version shown at the bottom (pubspec.yaml).
const String kAppVersion = '1.0.0';

/// Settings tab (screen 12): your name on top, then Security, Appearance,
/// Money and Data, and Delete all data on its own in red.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> with GrowInParts<SettingsScreen> {
  int _pieces = 1;

  @override
  int get allParts => _pieces;

  @override
  Duration get growDelay => const Duration(milliseconds: 100);

  Future<void> _editName(BuildContext context, WidgetRef ref, String current) async {
    final typed = await showTextDialog(context, title: 'Your name', action: 'Save', initial: current, hint: 'Aarav');
    final name = typed?.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name == null || name.isEmpty) return;
    await ref.read(appSettingsProvider.notifier).setUserName(name.length > 40 ? name.substring(0, 40) : name);
  }

  Future<void> _fingerprint(BuildContext context, WidgetRef ref, bool on) async {
    final n = ref.read(appSettingsProvider.notifier);
    if (!on) {
      await n.setBiometric(false);
      return;
    }
    final bio = ref.read(biometricsProvider);
    if (!await bio.isAvailable()) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Add a fingerprint in your phone settings first.')));
      }
      return;
    }
    if (await bio.authenticate('Confirm your fingerprint to unlock LenDen with it')) await n.setBiometric(true);
  }

  /// A bottom sheet of choices; returns the picked value.
  static Future<T?> _choose<T>(BuildContext context, String title, List<(T, String)> options, T current) {
    final c = context.ld;
    return showModalBottomSheet<T>(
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
            padding: const EdgeInsets.fromLTRB(Ld.space2, 0, Ld.space2, Ld.space2),
            child: Semantics(
              header: true,
              child: Text(title, style: LdType.headline.copyWith(color: c.text)),
            ),
          ),
          for (final (value, label) in options)
            Semantics(
              selected: value == current,
              inMutuallyExclusiveGroup: true,
              child: ListTile(
                title: Text(label, style: LdType.rowTitle.copyWith(color: c.text)),
                trailing: value == current ? Icon(Icons.check_rounded, color: c.brand) : null,
                onTap: () => Navigator.pop(context, value),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    if (!started) return ColoredBox(color: c.bg);
    final s = ref.watch(appSettingsProvider);
    final n = ref.read(appSettingsProvider.notifier);
    final f = ref.watch(moneyFormatterProvider);
    final access = ref.watch(contactsAccessProvider).value;
    final hasFinger = ref.watch(biometricAvailableProvider).value ?? false;
    const themeNames = <ThemeMode, String>{
      ThemeMode.system: 'System',
      ThemeMode.light: 'Light',
      ThemeMode.dark: 'Dark',
    };
    const glassNames = <GlassLevel, String>{GlassLevel.frosted: 'Frosted', GlassLevel.solid: 'Solid'};
    // Weak phones and high contrast never get the blur, whatever was picked.
    final alwaysSolid = ref.watch(solidGlassProvider) || MediaQuery.highContrastOf(context);
    String numberLabel(NumberStyle st) =>
        MoneyFormatter(style: st, currencyCode: s.currencyCode).number(const Money.units(100000));

    final pieces = <Widget>[
      const SizedBox(height: Ld.space3),
      LdCard(
        padding: const EdgeInsets.all(Ld.space4),
        child: Row(
          children: <Widget>[
            Avatar(name: s.userName.isEmpty ? '?' : s.userName, size: 48),
            const SizedBox(width: Ld.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    s.userName.isEmpty ? 'Your name' : s.userName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LdType.headline.copyWith(color: c.text),
                  ),
                  Text('Shown on Home and in PDF reports', style: LdType.caption.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
            LdIconButton(
              icon: Icons.edit_rounded,
              label: 'Change your name',
              onTap: () => _editName(context, ref, s.userName),
            ),
          ],
        ),
      ),
      const _Section('Security'),
      LdCard(
        child: Column(
          children: <Widget>[
            _Row(icon: Icons.pin_rounded, label: 'Change PIN', onTap: () => context.push('/settings/pin')),
            _divider(c),
            _SwitchRow(
              icon: Icons.fingerprint_rounded,
              label: 'Unlock with fingerprint',
              sub: hasFinger ? null : 'No fingerprint set up on this phone',
              value: s.biometricEnabled,
              onChanged: (v) => _fingerprint(context, ref, v),
            ),
            _divider(c),
            _Row(
              icon: Icons.help_outline_rounded,
              label: 'Security question',
              sub: s.securityQuestion.isEmpty ? null : s.securityQuestion,
              onTap: () => context.push('/settings/question'),
            ),
          ],
        ),
      ),
      const _Section('Appearance'),
      LdCard(
        child: Column(
          children: <Widget>[
            _Row(
              icon: Icons.contrast_rounded,
              label: 'Theme',
              value: themeNames[s.themeMode]!,
              onTap: () async {
                final v = await _choose(context, 'Theme', <(ThemeMode, String)>[
                  for (final e in themeNames.entries) (e.key, e.value),
                ], s.themeMode);
                if (v != null) await n.setThemeMode(v);
              },
            ),
            _divider(c),
            _Row(
              icon: Icons.blur_on_rounded,
              label: 'Glass level',
              sub: alwaysSolid ? 'Always Solid on this phone' : null,
              value: alwaysSolid ? 'Solid' : glassNames[s.glassLevel]!,
              onTap: () async {
                if (alwaysSolid) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Solid keeps LenDen smooth and easy to read on this phone.')),
                  );
                  return;
                }
                final v = await _choose(context, 'Glass level', <(GlassLevel, String)>[
                  for (final e in glassNames.entries) (e.key, e.value),
                ], s.glassLevel);
                if (v != null) await n.setGlassLevel(v);
              },
            ),
          ],
        ),
      ),
      const _Section('Money'),
      LdCard(
        child: Column(
          children: <Widget>[
            _Row(
              icon: Icons.currency_rupee_rounded,
              label: 'Currency',
              value: '${f.symbol} ${s.currencyCode}',
              onTap: () async {
                final v = await _choose(context, 'Currency', <(String, String)>[
                  for (final code in kCurrencies) (code, '${MoneyFormatter(currencyCode: code).symbol}  $code'),
                ], s.currencyCode);
                if (v != null) await n.setCurrency(v);
              },
            ),
            _divider(c),
            _Row(
              icon: Icons.format_list_numbered_rounded,
              label: 'Number format',
              value: f.number(const Money.units(100000)),
              onTap: () async {
                final v = await _choose(context, 'Number format', <(NumberStyle, String)>[
                  (NumberStyle.indian, 'Indian  ${numberLabel(NumberStyle.indian)}'),
                  (NumberStyle.international, 'International  ${numberLabel(NumberStyle.international)}'),
                ], s.numberStyle);
                if (v != null) await n.setNumberStyle(v);
              },
            ),
            _divider(c),
            _Row(
              icon: Icons.calendar_month_rounded,
              label: 'Week starts on',
              value: s.weekStartsMonday ? 'Monday' : 'Sunday',
              onTap: () async {
                final v = await _choose(context, 'Week starts on', const <(bool, String)>[
                  (true, 'Monday'),
                  (false, 'Sunday'),
                ], s.weekStartsMonday);
                if (v != null) await n.setWeekStartsMonday(v);
              },
            ),
          ],
        ),
      ),
      const _Section('Data'),
      LdCard(
        child: Column(
          children: <Widget>[
            _Row(
              icon: Icons.upload_file_rounded,
              label: 'Export CSV',
              value: 'Backup file',
              onTap: () => exportBackup(context, ref),
            ),
            _divider(c),
            _Row(
              icon: Icons.picture_as_pdf_rounded,
              label: 'Export PDF report',
              onTap: () => choosePdfExport(context, ref),
            ),
            _divider(c),
            _Row(icon: Icons.download_rounded, label: 'Import CSV', onTap: () => startImport(context, ref)),
            _divider(c),
            _Row(
              icon: Icons.contacts_rounded,
              label: 'Contacts access',
              value: switch (access) {
                ContactsAccess.granted => 'Allowed',
                null => '',
                _ => 'Not allowed',
              },
              onTap: () async {
                if (access == ContactsAccess.granted || access == ContactsAccess.blocked) {
                  await ref.read(phoneContactsSourceProvider).openSettings();
                } else {
                  await ref.read(contactsAccessProvider.notifier).allow();
                }
              },
            ),
            // Only where the law gives the user a choice about ads.
            // Asked only in view: it starts the ads SDK.
            if (shown && (ref.watch(adChoicesNeededProvider).value ?? false)) ...<Widget>[
              _divider(c),
              _Row(icon: Icons.ads_click_rounded, label: 'Ad choices', onTap: showAdChoices),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space2, Ld.space1, 0),
        child: Text(
          'Exported files are not encrypted. Keep them safe.',
          style: LdType.caption.copyWith(color: c.textSecondary),
        ),
      ),
      const _Section('About'),
      LdCard(
        child: Column(
          children: <Widget>[
            _Row(
              icon: Icons.privacy_tip_rounded,
              label: 'Privacy policy',
              onTap: () => context.push('/settings/privacy'),
            ),
            _divider(c),
            _Row(
              icon: Icons.description_rounded,
              label: 'Open source licences',
              onTap: () => showLicensePage(
                context: context,
                useRootNavigator: true,
                applicationName: 'LenDen',
                applicationVersion: kAppVersion,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: Ld.space6),
      LdCard(
        child: _Row(
          icon: Icons.delete_forever_rounded,
          label: 'Delete all data',
          sub: 'Needs your PIN. This cannot be undone.',
          danger: true,
          onTap: () => context.push('/settings/delete'),
        ),
      ),
      const SizedBox(height: Ld.space6),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(Icons.lock_rounded, size: 16, color: c.textSecondary),
          const SizedBox(width: Ld.space1),
          Flexible(
            child: Text(
              'Your entries stay on this phone',
              textAlign: TextAlign.center,
              style: LdType.caption.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: Ld.space1),
      Text(
        'LenDen $kAppVersion',
        textAlign: TextAlign.center,
        style: LdType.caption.copyWith(color: c.textTertiary),
      ),
    ];
    _pieces = pieces.length;
    grow();
    return ScreenScaffold(title: 'Settings', children: pieces.take(parts).toList());
  }

  static Widget _divider(LdColors c) => Divider(height: 1, indent: 64, color: c.hairline);
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space2),
    child: Semantics(
      header: true,
      child: Text(title, style: LdType.label.copyWith(color: context.ld.textSecondary)),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, this.danger = false});

  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: danger ? c.dangerTint : c.surface3, borderRadius: BorderRadius.circular(12)),
      child: Icon(icon, size: 20, color: danger ? c.danger : c.text),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap, this.value, this.sub, this.danger = false});

  final IconData icon;
  final String label;
  final String? value;
  final String? sub;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      container: true,
      button: true,
      label: <String>[label, ?sub, if (value != null && value!.isNotEmpty) value!].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space2),
            child: Row(
              children: <Widget>[
                _Badge(icon: icon, danger: danger),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: LdType.rowTitle.copyWith(color: danger ? c.danger : c.text)),
                      if (sub != null)
                        Text(
                          sub!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: LdType.caption.copyWith(color: c.textSecondary),
                        ),
                    ],
                  ),
                ),
                if (value != null && value!.isNotEmpty) ...<Widget>[
                  const SizedBox(width: Ld.space2),
                  // Not Flexible: next to the Expanded label it took half the
                  // row, so "System >" sat in the middle and labels wrapped.
                  AmountSlot(
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LdType.body.copyWith(color: c.textSecondary, fontSize: 14),
                    ),
                  ),
                ],
                Icon(Icons.chevron_right_rounded, size: 20, color: c.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.icon, required this.label, required this.value, required this.onChanged, this.sub});

  final IconData icon;
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space2, top: Ld.space2, bottom: Ld.space2),
            child: Row(
              children: <Widget>[
                _Badge(icon: icon),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: LdType.rowTitle.copyWith(color: c.text)),
                      if (sub != null) Text(sub!, style: LdType.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
                Switch(value: value, onChanged: onChanged, activeThumbColor: c.onBrand, activeTrackColor: c.brand),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
