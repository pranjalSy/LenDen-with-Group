import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/open_page.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../../lenden/ui/friend_picker.dart';
import '../data/phone_contacts.dart';

/// Turns a phone contact into who an entry is with (PRD "Contacts se dost"):
/// - several numbers: the user picks one;
/// - a friend already has that number: that friend;
/// - another friend has the same name: the user changes the name.
/// Nothing is saved here; the friend is made when the entry is saved.
/// Returns null if the user backs out.
Future<PickedFriend?> resolveContact(BuildContext context, WidgetRef ref, PhoneContact c) async {
  final repo = ref.read(lendenRepositoryProvider);
  String? phone;
  if (c.phones.length == 1) {
    phone = c.phones.single;
  } else if (c.phones.length > 1) {
    phone = await _pickNumber(context, c);
    if (phone == null) return null;
  }
  if (phone != null) {
    final same = await repo.personByPhone(phone);
    if (same != null) {
      final f = await repo.friend(same.id);
      return f == null ? null : PickedFriend.existing(f);
    }
  }
  var name = LendenRepository.cleanName(c.name);
  if (name.length > LendenRepository.maxName) name = name.substring(0, LendenRepository.maxName).trim();
  if (await repo.personByName(name) != null) {
    if (!context.mounted) return null;
    final renamed = await showDialog<String>(context: context, builder: (_) => _RenameDialog(name: name));
    if (renamed == null) return null;
    name = renamed;
  }
  return PickedFriend.newName(name, phone: phone);
}

/// Tapping a phone contact on the Contacts tab: a friend's ledger opens,
/// anyone else starts their first entry.
Future<void> startWithContact(BuildContext context, WidgetRef ref, PhoneContact c) async {
  final p = await resolveContact(context, ref, c);
  if (p == null || !context.mounted) return;
  if (p.friend != null) {
    await openFriend(context, p.friend!.id);
  } else {
    final q = Uri(queryParameters: <String, String>{
      'kind': 'gave',
      'name': p.newName!,
      if (p.phone != null) 'phone': p.phone!,
    }).query;
    await context.push('/entry/new?$q');
  }
}

Future<String?> _pickNumber(BuildContext context, PhoneContact c) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: context.ld.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) {
      final cl = context.ld;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space5, Ld.space5, Ld.space5),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Semantics(
            header: true,
            child: Text('Which number for ${c.name}?', style: LdType.headline.copyWith(color: cl.text)),
          ),
          const SizedBox(height: Ld.space3),
          for (final p in c.phones)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.phone_rounded, color: cl.textSecondary),
              title: Text(p, style: LdType.rowTitle.copyWith(color: cl.text)),
              onTap: () => Navigator.pop(context, p),
            ),
        ]),
      );
    },
  );
}

class _RenameDialog extends ConsumerStatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  ConsumerState<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends ConsumerState<_RenameDialog> {
  late final _ctl = TextEditingController(text: '${widget.name} ');
  String? _error;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _ok() async {
    final name = LendenRepository.cleanName(_ctl.text);
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    if (await ref.read(lendenRepositoryProvider).personByName(name) != null) {
      setState(() => _error = 'That name is taken too. Try another.');
      return;
    }
    if (mounted) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change the name'),
      content: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Text(
          'You already have a friend called ${widget.name}. Give this one a different name, like "${widget.name} Office".',
          style: LdType.body.copyWith(color: context.ld.textSecondary),
        ),
        const SizedBox(height: Ld.space4),
        LdTextField(
          label: 'Name',
          controller: _ctl,
          autofocus: true,
          maxLength: LendenRepository.maxName,
          textCapitalization: TextCapitalization.words,
          error: _error,
          onSubmitted: (_) => _ok(),
        ),
      ]),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _ok, child: const Text('Continue')),
      ],
    );
  }
}
