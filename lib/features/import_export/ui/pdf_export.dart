import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/pdf_report.dart';
import '../logic/backup_providers.dart';

/// Loads the bundled Roboto for PDFs. Tests replace this.
final pdfFontsProvider = Provider<Future<(pw.Font, pw.Font)> Function()>(
  (ref) => () async => (
        pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/Roboto-Regular.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/Roboto-Bold.ttf')),
      ),
);

/// Builds the PDF report (all friends, or only [personId]) and shares it.
Future<void> exportPdf(BuildContext context, WidgetRef ref, {String? personId}) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(lendenRepositoryProvider);
  final now = ref.read(clockProvider)();
  final all = await repo.watchFriends().first;
  final chosen = personId == null ? all : all.where((f) => f.id == personId).toList();
  final friends = <ReportFriend>[
    for (final f in chosen)
      ReportFriend(
        friend: f,
        entries: await repo.watchEntries(from: DateTime(1900), to: DateTime(9999), personId: f.id).first,
      ),
  ];
  final (regular, bold) = await ref.read(pdfFontsProvider)();
  final bytes = await PdfReport(regular: regular, bold: bold).build(
    userName: ref.read(appSettingsProvider).userName,
    now: now,
    fmt: ref.read(moneyFormatterProvider),
    friends: friends,
    single: personId != null,
  );
  final name = PdfReport.fileName(now, friend: personId == null || chosen.isEmpty ? null : chosen.single.name);
  try {
    await ref.read(backupFilesProvider).shareBytes(name, bytes, 'application/pdf');
  } on Object {
    messenger.showSnackBar(const SnackBar(content: Text("Couldn't share the report. Try again.")));
  }
}

/// Settings › Export PDF report: every friend, or pick one.
Future<void> choosePdfExport(BuildContext context, WidgetRef ref) async {
  final c = context.ld;
  final friends = ref.read(friendsProvider).value ?? const <Friend>[];
  final picked = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(Ld.space4), children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(Ld.space2, 0, Ld.space2, Ld.space2),
          child: Semantics(header: true, child: Text('PDF report', style: LdType.headline.copyWith(color: c.text))),
        ),
        ListTile(
          leading: Icon(Icons.groups_rounded, color: c.brand),
          title: Text('All friends', style: LdType.rowTitle.copyWith(color: c.text)),
          subtitle: Text('${friends.length} ${friends.length == 1 ? 'friend' : 'friends'}, with a summary'),
          onTap: () => Navigator.pop(context, ''),
        ),
        if (friends.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space2, Ld.space3, Ld.space2, Ld.space1),
            child: Text('Or one friend', style: LdType.label.copyWith(color: c.textSecondary)),
          ),
        for (final f in friends)
          ListTile(
            title: Text(f.name, style: LdType.rowTitle.copyWith(color: c.text)),
            onTap: () => Navigator.pop(context, f.id),
          ),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  await exportPdf(context, ref, personId: picked.isEmpty ? null : picked);
}
