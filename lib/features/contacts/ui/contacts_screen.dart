import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/money/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../../../shared/widgets/step_frame.dart' show LdTextField;
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';

/// Contacts tab (screen 3): search, Recent (5, sideways), then friends A to Z
/// with their balance. Phone contacts come with the permission flow.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _match(Friend f) =>
      _q.isEmpty || f.name.toLowerCase().contains(_q) || (f.phone?.replaceAll(' ', '').contains(_q) ?? false);

  void _open(Friend f) => context.push('/contacts/${f.id}');

  Future<void> _addByName() async {
    final id = await showDialog<String>(context: context, builder: (context) => const _AddFriendDialog());
    if (id != null && mounted) context.push('/contacts/$id');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final all = ref.watch(friendsProvider).value ?? const <Friend>[];
    final recent = ref.watch(recentFriendsProvider).where(_match).toList();
    final friends = all.where(_match).toList();

    final letters = <String, List<Friend>>{};
    for (final f in friends) {
      final l = f.name.characters.first.toUpperCase();
      (letters[RegExp(r'[A-Z]').hasMatch(l) ? l : '#'] ??= <Friend>[]).add(f);
    }

    return ScreenScaffold(
      title: 'Contacts',
      trailing: LdIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Add by name', onTap: _addByName),
      children: <Widget>[
        const SizedBox(height: Ld.space3),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          style: LdType.body.copyWith(color: c.text),
          cursorColor: c.brand,
          decoration: InputDecoration(
            hintText: 'Search friends',
            hintStyle: LdType.body.copyWith(color: c.textTertiary),
            prefixIcon: Icon(Icons.search_rounded, color: c.textTertiary),
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: Icon(Icons.close_rounded, color: c.textSecondary),
                    onPressed: () => setState(() {
                      _search.clear();
                      _q = '';
                    }),
                  ),
            filled: true,
            fillColor: c.surface3,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(Ld.radiusFull), borderSide: BorderSide.none),
          ),
        ),
        if (all.isEmpty)
          EmptyState(
            icon: Icons.person_rounded,
            title: 'No friends yet',
            message: 'Add a friend by name, or save your first entry with someone new.',
            action: FilledButton.icon(
              onPressed: _addByName,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text('Add a friend'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, Ld.sizeControl)),
            ),
          )
        else ...<Widget>[
          if (recent.isNotEmpty) ...<Widget>[
            _Section(title: 'Recent', trailing: 'Last ${recent.length}'),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: Ld.space2),
                itemBuilder: (context, i) => _RecentTile(friend: recent[i], onTap: () => _open(recent[i])),
              ),
            ),
          ],
          _Section(title: 'Friends', trailing: '${friends.length}'),
          if (friends.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Ld.space6),
              child: Text('No friend matches "${_search.text.trim()}".',
                  textAlign: TextAlign.center, style: LdType.body.copyWith(color: c.textSecondary)),
            ),
          for (final group in letters.entries) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space3, 0, Ld.space2),
              child: Text(group.key, style: LdType.label.copyWith(color: c.textSecondary)),
            ),
            LdCard(
              child: Column(children: <Widget>[
                for (var i = 0; i < group.value.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, indent: 68, color: c.hairline),
                  _FriendRow(friend: group.value[i], onTap: () => _open(group.value[i])),
                ],
              ]),
            ),
          ],
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space3),
      child: Row(children: <Widget>[
        Semantics(header: true, child: Text(title, style: LdType.headline.copyWith(color: c.text))),
        const Spacer(),
        Text(trailing, style: LdType.caption.copyWith(color: c.textSecondary)),
      ]),
    );
  }
}

/// What a balance says in words, for rows and Recent.
({String word, MoneyDirection dir}) _balanceWord(Money b) {
  if (b.isPositive) return (word: "You'll get", dir: MoneyDirection.get);
  if (b.isNegative) return (word: 'You owe', dir: MoneyDirection.owe);
  return (word: 'Settled', dir: MoneyDirection.neutral);
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.friend, required this.onTap});

  final Friend friend;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final w = _balanceWord(friend.balance);
    return Semantics(
      button: true,
      label: '${friend.name}, ${w.word}',
      onTap: onTap,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ld.radiusCard),
          side: BorderSide(color: c.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 80,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Ld.space1, vertical: Ld.space3),
              child: Column(children: <Widget>[
                Avatar(name: friend.name),
                const SizedBox(height: Ld.space2),
                Text(friend.firstName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.micro.copyWith(color: c.text)),
                const SizedBox(height: 2),
                if (friend.balance.isZero)
                  Text('Settled', style: LdType.micro.copyWith(color: c.textSecondary))
                else
                  AmountText(friend.balance.abs(),
                      style: LdType.micro, direction: w.dir, showSign: true, colorAmount: true),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend, required this.onTap});

  final Friend friend;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final w = _balanceWord(friend.balance);
    final color = switch (w.dir) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      MoneyDirection.neutral => c.textSecondary,
    };
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Ld.sizeRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
          child: Row(children: <Widget>[
            Avatar(name: friend.name),
            const SizedBox(width: Ld.space3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(friend.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.rowTitle.copyWith(color: c.text)),
                if (friend.phone != null)
                  Text(friend.phone!, style: LdType.caption.copyWith(color: c.textSecondary)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
              AmountText(friend.balance.abs(),
                  style: LdType.amount, direction: w.dir, showSign: !friend.balance.isZero, colorAmount: true),
              Text(w.word, style: LdType.micro.copyWith(color: color)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _AddFriendDialog extends ConsumerStatefulWidget {
  const _AddFriendDialog();

  @override
  ConsumerState<_AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends ConsumerState<_AddFriendDialog> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = LendenRepository.cleanName(_name.text);
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    try {
      final id = await ref.read(lendenRepositoryProvider).addPerson(name);
      if (mounted) Navigator.pop(context, id);
    } on DuplicateNameError {
      setState(() => _error = 'You already have a friend called $name. Try another name, like "$name Office".');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a friend'),
      content: LdTextField(
        label: 'Name',
        controller: _name,
        autofocus: true,
        maxLength: LendenRepository.maxName,
        textCapitalization: TextCapitalization.words,
        error: _error,
        onSubmitted: (_) => _save(),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _save, child: const Text('Add')),
      ],
    );
  }
}
