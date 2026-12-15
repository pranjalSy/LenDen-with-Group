import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/ld_card.dart';

/// What the "+" menu opens.
enum EntryKind { gave, took, split }

/// Placeholder for the Lent / Borrowed / Group split forms (Phase 4 and 5).
class EntryFormScreen extends StatelessWidget {
  const EntryFormScreen({super.key, required this.kind});

  final EntryKind kind;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final title = switch (kind) {
      EntryKind.gave => 'Lent money',
      EntryKind.took => 'Borrowed money',
      EntryKind.split => 'Split a bill',
    };
    return Scaffold(
      body: SafeArea(
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, 0),
            child: Row(children: <Widget>[
              LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => context.pop()),
              Expanded(
                child: Text(title, textAlign: TextAlign.center, style: LdType.headline.copyWith(color: c.text)),
              ),
              const SizedBox(width: 44),
            ]),
          ),
          const Expanded(
            child: Center(
              child: EmptyState(
                icon: Icons.edit_note_rounded,
                title: 'Form coming next',
                message: 'Amount, title, person, date and note are built in Phase 4.',
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
