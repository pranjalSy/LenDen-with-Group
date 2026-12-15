import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../contacts/logic/contacts_providers.dart';
import '../../contacts/ui/contact_pick.dart';
import '../data/lenden_repository.dart';
import '../logic/lenden_providers.dart';

/// Who an entry is with: an existing friend, or a new name to add on save.
class PickedFriend {
  const PickedFriend.existing(Friend this.friend)
      : newName = null,
        _newPhone = null;
  const PickedFriend.newName(String this.newName, {String? phone})
      : friend = null,
        _newPhone = phone;

  final Friend? friend;
  final String? newName;
  final String? _newPhone;

  String get name => friend?.name ?? newName!;
  String? get phone => friend?.phone ?? _newPhone;
}

/// Opens the sheet to pick a friend or type a new name.
Future<PickedFriend?> showFriendPicker(BuildContext context, {required String title}) {
  return showModalBottomSheet<PickedFriend>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.ld.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
    builder: (context) => FractionallySizedBox(heightFactor: 0.85, child: _FriendPicker(title: title)),
  );
}

class _FriendPicker extends ConsumerStatefulWidget {
  const _FriendPicker({required this.title});

  final String title;

  @override
  ConsumerState<_FriendPicker> createState() => _FriendPickerState();
}

class _FriendPickerState extends ConsumerState<_FriendPicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final all = ref.watch(friendsProvider).value ?? const <Friend>[];
    final typed = LendenRepository.cleanName(_q.text);
    final lower = typed.toLowerCase();
    final shown = typed.isEmpty ? all : all.where((f) => f.name.toLowerCase().contains(lower)).toList();
    final exact = all.any((f) => f.name.toLowerCase() == lower);
    final canAdd = typed.isNotEmpty && !exact && typed.length <= LendenRepository.maxName;
    // Phone contacts who aren't friends yet (only with contacts permission).
    final contacts = ref
        .watch(contactRowsProvider)
        .where((r) => r.friend == null && r.contact != null && matchesSearch(typed, r.name, r.phone))
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space4, Ld.space5, Ld.space3),
          child: Row(children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(widget.title, style: LdType.headline.copyWith(color: c.text)),
              ),
            ),
            LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.pop(context)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Ld.space5),
          child: TextField(
            controller: _q,
            autofocus: all.isEmpty,
            maxLength: LendenRepository.maxName,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (canAdd) Navigator.pop(context, PickedFriend.newName(typed));
            },
            style: LdType.body.copyWith(color: c.text),
            cursorColor: c.brand,
            decoration: InputDecoration(
              hintText: all.isEmpty ? "Friend's name" : 'Search or type a new name',
              hintStyle: LdType.body.copyWith(color: c.textTertiary),
              prefixIcon: Icon(Icons.search_rounded, color: c.textTertiary),
              filled: true,
              fillColor: c.surface3,
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Ld.radiusFull), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(height: Ld.space2),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space3, vertical: Ld.space2),
            children: <Widget>[
              if (canAdd)
                _Row(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
                    child: Icon(Icons.person_add_alt_1_rounded, color: c.brand, size: 20),
                  ),
                  title: 'Add "$typed"',
                  subtitle: 'New friend',
                  onTap: () => Navigator.pop(context, PickedFriend.newName(typed)),
                ),
              for (final f in shown)
                _Row(
                  leading: Avatar(name: f.name),
                  title: f.name,
                  subtitle: f.phone,
                  trailing: f.balance.isZero
                      ? null
                      : AmountText(
                          f.balance.abs(),
                          style: LdType.caption,
                          direction: f.balance.isNegative ? MoneyDirection.owe : MoneyDirection.get,
                          showSign: true,
                          colorAmount: true,
                        ),
                  onTap: () => Navigator.pop(context, PickedFriend.existing(f)),
                ),
              if (contacts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Ld.space2, Ld.space4, Ld.space2, Ld.space2),
                  child: Text('From your contacts', style: LdType.label.copyWith(color: c.textSecondary)),
                ),
              for (final r in contacts)
                _Row(
                  leading: Avatar(name: r.name),
                  title: r.name,
                  subtitle: r.phone,
                  onTap: () async {
                    final p = await resolveContact(context, ref, r.contact!);
                    if (p != null && context.mounted) Navigator.pop(context, p);
                  },
                ),
              if (all.isEmpty && !canAdd && contacts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Ld.space6),
                  child: Text(
                    'No friends yet. Type a name to add one.',
                    textAlign: TextAlign.center,
                    style: LdType.body.copyWith(color: c.textSecondary),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.title, this.subtitle, this.trailing, required this.onTap});

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return InkWell(
      borderRadius: BorderRadius.circular(Ld.radiusChip),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Ld.space2, vertical: Ld.space2),
        child: Row(children: <Widget>[
          leading,
          const SizedBox(width: Ld.space3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.rowTitle.copyWith(color: c.text)),
              if (subtitle != null)
                Text(subtitle!, style: LdType.caption.copyWith(color: c.textSecondary)),
            ]),
          ),
          ?trailing,
        ]),
      ),
    );
  }
}
