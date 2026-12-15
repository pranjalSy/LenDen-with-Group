import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/screen_scaffold.dart';

/// Contacts tab. Phase 4 adds: sticky search, Recent (5, horizontal),
/// friends with balances, and phone contacts after permission.
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return ScreenScaffold(
      title: 'Contacts',
      children: <Widget>[
        const SizedBox(height: Ld.space3),
        _SearchField(color: c.surface3, hint: c.textTertiary),
        const EmptyState(
          icon: Icons.person_rounded,
          title: 'No friends yet',
          message: 'People you add, or pick from your phone contacts, show up here with their balance.',
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.color, required this.hint});

  final Color color;
  final Color hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: Ld.sizeControl,
      padding: const EdgeInsets.symmetric(horizontal: Ld.space4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Ld.radiusFull)),
      child: Row(children: <Widget>[
        Icon(Icons.search_rounded, color: hint, size: 22),
        const SizedBox(width: Ld.space2),
        Text('Search friends and contacts', style: LdType.body.copyWith(color: hint)),
      ]),
    );
  }
}
