import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/dates.dart';
import '../../../core/money/money.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../data/backup_csv.dart';
import '../data/backup_repository.dart';
import '../logic/backup_providers.dart';

/// Export CSV: warns that the file isn't encrypted, then shares it.
Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.lock_open_rounded),
      title: const Text('Export a backup'),
      content: const Text(
        "The file isn't encrypted: anyone who gets it can read your entries. Keep it somewhere safe.",
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Export')),
      ],
    ),
  );
  if (ok != true) return;
  final csv = await ref.read(backupRepositoryProvider).exportCsv();
  final name = BackupCsv.fileName(ref.read(clockProvider)());
  await ref.read(backupFilesProvider).share(name, csv, 'text/csv');
}

/// Import CSV: pick the file, read it, then open the preview.
Future<void> startImport(BuildContext context, WidgetRef ref) async {
  String? text;
  try {
    text = await ref.read(backupFilesProvider).pickCsv();
  } on BackupFileError catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    return;
  }
  if (text == null || !context.mounted) return;
  await context.push('/settings/import', extra: BackupCsv.decode(text));
}

/// The preview before anything is written (TRD "Import algorithm"):
/// errors with their lines, or what Merge would do, or Replace all.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key, required this.backup});

  final ParsedBackup backup;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  late final Future<ImportPlan>? _plan = widget.backup.ok
      ? ref.read(backupRepositoryProvider).plan(widget.backup)
      : null;
  bool _replace = false;
  final Set<int> _useFile = <int>{};
  final Set<int> _skip = <int>{};
  bool _busy = false;

  /// What the import did; the button then shows its tick.
  ImportSummary? _summary;

  Future<void> _run(ImportPlan plan) async {
    final repo = ref.read(backupRepositoryProvider);
    if (_replace) {
      final c = context.ld;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(Icons.warning_amber_rounded, color: c.danger),
          title: const Text('Replace everything?'),
          content: const Text(
            "Every friend, entry, bill and group now in LenDen is deleted and this file's data takes its place. This can't be undone.",
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: c.danger),
              child: const Text('Replace all'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final s = _replace
          ? await repo.replaceAll(widget.backup)
          : await repo.merge(plan, useFile: _useFile, skip: _skip);
      if (mounted) setState(() => _summary = s);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After the tick: what was imported, then back to Settings.
  Future<void> _finish() async {
    final s = _summary!;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.check_circle_rounded, color: context.ld.brand),
        title: const Text('Import done'),
        content: Text(
          <String>[
            '${s.added} added',
            if (!_replace) '${s.skipped} already here, skipped',
            if (s.changed > 0) '${s.changed} updated from the file',
            if (s.friends > 0) '${s.friends} new ${s.friends == 1 ? 'friend' : 'friends'}',
          ].join('\n'),
        ),
        actions: <Widget>[TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final b = widget.backup;
    return StepFrame(
      onBack: () => context.pop(),
      bottom: b.ok
          ? FutureBuilder<ImportPlan>(
              future: _plan,
              builder: (context, snap) => PrimaryButton(
                label: _replace ? 'Replace all' : 'Import',
                busy: _busy || snap.data == null,
                done: _summary != null,
                onDone: _finish,
                onPressed: snap.data == null ? null : () => _run(snap.data!),
              ),
            )
          : SecondaryButton(label: 'Close', onPressed: () => context.pop()),
      child: b.ok ? _preview(c, b) : _errors(c, b),
    );
  }

  Widget _errors(LdColors c, ParsedBackup b) {
    final shown = b.errors.take(50).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const StepHeading(
          title: "This file can't be imported",
          body: 'Nothing was changed. Fix these lines, or export a fresh backup from LenDen.',
        ),
        const SizedBox(height: Ld.space4),
        LdCard(
          padding: const EdgeInsets.all(Ld.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final e in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: Ld.space2),
                  child: Text(
                    e.line > 0 ? 'Line ${e.line}: ${e.message}' : e.message,
                    style: LdType.body.copyWith(color: c.danger),
                  ),
                ),
              if (b.errors.length > shown.length)
                Text(
                  '…and ${b.errors.length - shown.length} more.',
                  style: LdType.caption.copyWith(color: c.textSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(LdColors c, ParsedBackup b) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        StepHeading(
          title: 'Import CSV',
          body:
              '${b.persons.length} friends · ${b.groups.length} groups · ${b.bills.length} bills · '
              '${b.entries.length} entries in this file.',
        ),
        const SizedBox(height: Ld.space4),
        _Mode(replace: _replace, onChanged: (v) => setState(() => _replace = v)),
        const SizedBox(height: Ld.space4),
        if (_replace)
          LdCard(
            padding: const EdgeInsets.all(Ld.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.warning_amber_rounded, color: c.danger),
                    const SizedBox(width: Ld.space2),
                    Expanded(
                      child: Text(
                        'Everything in LenDen now is replaced by this file.',
                        style: LdType.label.copyWith(color: c.danger),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Ld.space3),
                Text(
                  'Export a backup first, so you can go back if you need to.',
                  style: LdType.body.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: Ld.space3),
                SecondaryButton(
                  label: 'Export a backup first',
                  icon: Icons.upload_file_rounded,
                  onPressed: () => exportBackup(context, ref),
                ),
              ],
            ),
          )
        else
          FutureBuilder<ImportPlan>(
            future: _plan,
            builder: (context, snap) {
              final plan = snap.data;
              if (plan == null) return const SizedBox(height: 120);
              return _MergeSummary(plan: plan, useFile: _useFile, skip: _skip, onChanged: () => setState(() {}));
            },
          ),
      ],
    );
  }
}

class _Mode extends StatelessWidget {
  const _Mode({required this.replace, required this.onChanged});

  final bool replace;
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
            height: 40,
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
      child: Row(children: <Widget>[part('Merge', !replace, false), part('Replace all', replace, true)]),
    );
  }
}

class _MergeSummary extends ConsumerWidget {
  const _MergeSummary({required this.plan, required this.useFile, required this.skip, required this.onChanged});

  final ImportPlan plan;
  final Set<int> useFile;
  final Set<int> skip;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Ld.space1),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: c.textSecondary),
          const SizedBox(width: Ld.space3),
          Expanded(
            child: Text(text, style: LdType.body.copyWith(color: c.text)),
          ),
        ],
      ),
    );
    String what(EntryRowLike e) =>
        '${e.name} · ${e.type == 'gave' ? 'gave' : 'took'} ${fmt.format(Money(e.amount))} · '
        '${LdDates.full(LdDates.fromDb(e.date))}';

    final changed = plan.changed;
    final dups = plan.maybeDuplicates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        LdCard(
          padding: const EdgeInsets.all(Ld.space4),
          child: Column(
            children: <Widget>[
              line(Icons.add_circle_outline_rounded, '${plan.count(ImportStatus.added) + dups.length} new entries'),
              line(Icons.check_rounded, '${plan.count(ImportStatus.same)} already here, skipped'),
              if (changed.isNotEmpty) line(Icons.edit_note_rounded, '${changed.length} changed since this file'),
              if (plan.newPersons.isNotEmpty)
                line(Icons.person_add_alt_1_rounded, '${plan.newPersons.length} new friends'),
              if (plan.newGroups.isNotEmpty) line(Icons.groups_rounded, '${plan.newGroups.length} new groups'),
            ],
          ),
        ),
        if (changed.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space5, Ld.space1, Ld.space2),
            child: Text('Changed', style: LdType.headline.copyWith(color: c.text)),
          ),
          Text(
            'These were edited after the file was made. Keep the app\'s version, or switch on to use the file\'s.',
            style: LdType.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: Ld.space2),
          LdCard(
            child: Column(
              children: <Widget>[
                for (final e in changed)
                  SwitchListTile(
                    value: useFile.contains(e.file.line),
                    onChanged: (v) {
                      v ? useFile.add(e.file.line) : useFile.remove(e.file.line);
                      onChanged();
                    },
                    title: Text('File: ${what(EntryRowLike.file(e))}', style: LdType.label.copyWith(color: c.text)),
                    subtitle: Text(
                      'App: ${what(EntryRowLike.app(e))}',
                      style: LdType.caption.copyWith(color: c.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (dups.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space5, Ld.space1, Ld.space2),
            child: Text('Maybe duplicates', style: LdType.headline.copyWith(color: c.text)),
          ),
          Text(
            'LenDen already has an entry with the same friend, day and amount. Untick any you don\'t want added.',
            style: LdType.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: Ld.space2),
          LdCard(
            child: Column(
              children: <Widget>[
                for (final e in dups)
                  CheckboxListTile(
                    value: !skip.contains(e.file.line),
                    onChanged: (v) {
                      v == true ? skip.remove(e.file.line) : skip.add(e.file.line);
                      onChanged();
                    },
                    title: Text(what(EntryRowLike.file(e)), style: LdType.label.copyWith(color: c.text)),
                    subtitle: Text('Line ${e.file.line}', style: LdType.caption.copyWith(color: c.textSecondary)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The few fields a preview line shows, from the file or from the app.
class EntryRowLike {
  EntryRowLike.file(PlannedEntry e)
    : name = e.file.personName,
      type = e.file.row.type,
      amount = e.file.row.amountPaise,
      date = e.file.row.date;

  EntryRowLike.app(PlannedEntry e)
    : name = e.file.personName,
      type = e.existing!.type,
      amount = e.existing!.amountPaise,
      date = e.existing!.date;

  final String name;
  final String type;
  final int amount;
  final String date;
}
