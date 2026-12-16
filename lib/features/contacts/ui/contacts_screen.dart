import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/money/money.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/phone_contacts.dart';
import '../logic/contacts_providers.dart';
import 'contact_pick.dart';

/// Contacts tab (screen 3): a search bar that stays on top, Recent (5,
/// sideways), then friends and phone contacts A to Z. Without contacts
/// access a card asks for it; friends by name still work.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _search = TextEditingController();
  String _q = '';
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Back from Android settings: the permission may have changed.
    _life = AppLifecycleListener(onResume: () => ref.invalidate(contactsAccessProvider));
  }

  @override
  void dispose() {
    _life.dispose();
    _search.dispose();
    super.dispose();
  }

  void _openFriend(Friend f) => context.push('/contacts/${f.id}');

  void _openRow(ContactRow r) {
    if (r.friend != null) {
      _openFriend(r.friend!);
    } else {
      startWithContact(context, ref, r.contact!);
    }
  }

  Future<void> _addByName() async {
    final id = await showDialog<String>(context: context, builder: (context) => const _AddFriendDialog());
    if (id != null && mounted) context.push('/contacts/$id');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final access = ref.watch(contactsAccessProvider).value;
    final granted = access == ContactsAccess.granted;
    final cardHidden = ref.watch(contactsCardHiddenProvider);
    final recent = ref.watch(recentFriendsProvider).where((f) => matchesSearch(_q, f.name, f.phone)).toList();
    final all = ref.watch(contactRowsProvider);
    final rows = all.where((r) => matchesSearch(_q, r.name, r.phone)).toList();
    final bottom = MediaQuery.paddingOf(context).bottom;

    // Flat list for a lazy sliver: letter headers, then rows; each row knows
    // if it starts or ends its letter's card.
    final items = <_Item>[];
    for (var i = 0; i < rows.length; i++) {
      final l = _letter(rows[i].name);
      final first = i == 0 || _letter(rows[i - 1].name) != l;
      final last = i == rows.length - 1 || _letter(rows[i + 1].name) != l;
      if (first) items.add(_Item.letter(l));
      items.add(_Item.row(rows[i], first: first, last: last));
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, 0),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text('Contacts', style: LdType.title.copyWith(color: c.text)),
                        ),
                      ),
                      LdIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Add by name', onTap: _addByName),
                    ],
                  ),
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _SearchHeader(
                color: c.bg,
                child: _SearchField(
                  controller: _search,
                  hint: granted ? 'Search ${all.length} contacts' : 'Search friends',
                  onChanged: (v) => setState(() => _q = v.trim()),
                  onClear: () => setState(() {
                    _search.clear();
                    _q = '';
                  }),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Ld.space5),
              sliver: SliverList.list(
                children: <Widget>[
                  if (!granted && !cardHidden && access != null && _q.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: Ld.space4),
                      child: _AccessCard(
                        blocked: access == ContactsAccess.blocked,
                        onAllow: () => ref.read(contactsAccessProvider.notifier).allow(),
                        onNotNow: () => ref.read(contactsCardHiddenProvider.notifier).hide(),
                      ),
                    ),
                  if (all.isEmpty && (granted || cardHidden || access == null))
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
                    ),
                  if (recent.isNotEmpty) ...<Widget>[
                    _Section(title: 'Recent', trailing: 'Last ${recent.length}'),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: recent.length,
                        separatorBuilder: (_, _) => const SizedBox(width: Ld.space2),
                        itemBuilder: (context, i) =>
                            _RecentTile(friend: recent[i], onTap: () => _openFriend(recent[i])),
                      ),
                    ),
                  ],
                  if (all.isNotEmpty) _Section(title: granted ? 'All contacts' : 'Friends', trailing: '${rows.length}'),
                  if (all.isNotEmpty && rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(Ld.space6),
                      child: Text(
                        'No one matches "$_q".',
                        textAlign: TextAlign.center,
                        style: LdType.body.copyWith(color: c.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(Ld.space5, 0, Ld.space5, ScreenScaffold.navClearance + bottom),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final it = items[i];
                  if (it.letter != null) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space3, 0, Ld.space2),
                      child: Text(it.letter!, style: LdType.label.copyWith(color: c.textSecondary)),
                    );
                  }
                  return _CardSlice(
                    first: it.first,
                    last: it.last,
                    child: _ContactRowTile(row: it.row!, onTap: () => _openRow(it.row!)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _letter(String name) {
  final l = name.characters.first.toUpperCase();
  return RegExp('[A-Z]').hasMatch(l) ? l : '#';
}

class _Item {
  const _Item.letter(String this.letter) : row = null, first = false, last = false;
  const _Item.row(ContactRow this.row, {required this.first, required this.last}) : letter = null;

  final String? letter;
  final ContactRow? row;
  final bool first;
  final bool last;
}

/// One row's piece of its letter's card: rounded top on the first row,
/// rounded bottom on the last, a hairline between.
class _CardSlice extends StatelessWidget {
  const _CardSlice({required this.first, required this.last, required this.child});

  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    const r = Radius.circular(Ld.radiusCard);
    final side = BorderSide(color: c.hairline);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero),
        border: Border(top: first ? side : BorderSide.none, bottom: side, left: side, right: side),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero),
        child: child,
      ),
    );
  }
}

class _SearchHeader extends SliverPersistentHeaderDelegate {
  _SearchHeader({required this.color, required this.child});

  final Color color;
  final Widget child;

  static const double _h = Ld.sizeControl + Ld.space3 * 2;

  @override
  double get minExtent => _h;
  @override
  double get maxExtent => _h;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox.expand(
    child: ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Ld.space5),
        child: Center(
          child: SizedBox(height: Ld.sizeControl, child: child),
        ),
      ),
    ),
  );

  @override
  bool shouldRebuild(_SearchHeader old) => old.child != child || old.color != color;
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.hint, required this.onChanged, required this.onClear});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: LdType.body.copyWith(color: c.text),
      cursorColor: c.brand,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: LdType.body.copyWith(color: c.textTertiary),
        prefixIcon: Icon(Icons.search_rounded, color: c.textTertiary),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: Icon(Icons.close_rounded, color: c.textSecondary),
                onPressed: onClear,
              ),
        filled: true,
        fillColor: c.surface3,
        contentPadding: EdgeInsets.zero,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Ld.radiusFull), borderSide: BorderSide.none),
      ),
      expands: true,
      maxLines: null,
      textAlignVertical: TextAlignVertical.center,
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.blocked, required this.onAllow, required this.onNotNow});

  final bool blocked;
  final VoidCallback onAllow;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return LdCard(
      padding: const EdgeInsets.all(Ld.space5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
            child: Icon(Icons.contacts_rounded, color: c.brand, size: 22),
          ),
          const SizedBox(height: Ld.space3),
          Semantics(
            header: true,
            child: Text('See your phone contacts here', style: LdType.headline.copyWith(color: c.text)),
          ),
          const SizedBox(height: Ld.space2),
          Text(
            blocked
                ? 'Contacts access is off for LenDen. Turn it on in Settings to pick friends from your contacts.'
                : 'Pick friends straight from your contacts. LenDen only reads names and numbers, and they never leave this phone.',
            style: LdType.body.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: Ld.space4),
          PrimaryButton(label: blocked ? 'Open settings' : 'Allow contacts', onPressed: onAllow),
          const SizedBox(height: Ld.space2),
          SecondaryButton(label: 'Not now', onPressed: onNotNow),
        ],
      ),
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
      child: Row(
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(title, style: LdType.headline.copyWith(color: c.text)),
          ),
          const Spacer(),
          Text(trailing, style: LdType.caption.copyWith(color: c.textSecondary)),
        ],
      ),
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
              child: Column(
                children: <Widget>[
                  Avatar(name: friend.name),
                  const SizedBox(height: Ld.space2),
                  Text(
                    friend.firstName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LdType.micro.copyWith(color: c.text),
                  ),
                  const SizedBox(height: 2),
                  if (friend.balance.isZero)
                    Text('Settled', style: LdType.micro.copyWith(color: c.textSecondary))
                  else
                    AmountText(
                      friend.balance.abs(),
                      style: LdType.micro,
                      direction: w.dir,
                      showSign: true,
                      colorAmount: true,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactRowTile extends StatelessWidget {
  const _ContactRowTile({required this.row, required this.onTap});

  final ContactRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final f = row.friend;
    final w = f == null ? null : _balanceWord(f.balance);
    final color = switch (w?.dir) {
      MoneyDirection.get => c.get,
      MoneyDirection.owe => c.owe,
      _ => c.textSecondary,
    };
    return Consumer(
      builder: (context, ref, _) {
        final fmt = ref.watch(moneyFormatterProvider);
        final label = <String>[
          row.name,
          ?row.phone,
          if (f == null)
            'add an entry'
          else if (f.balance.isZero)
            'Settled'
          else
            '${w!.word} ${fmt.format(f.balance.abs())}',
        ].join(', ');
        return _tile(context, c, f, w, color, label);
      },
    );
  }

  Widget _tile(
    BuildContext context,
    LdColors c,
    Friend? f,
    ({String word, MoneyDirection dir})? w,
    Color color,
    String label,
  ) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Ld.sizeRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
            child: Row(
              children: <Widget>[
                Avatar(name: row.name),
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LdType.rowTitle.copyWith(color: c.text),
                      ),
                      if (row.phone != null) Text(row.phone!, style: LdType.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
                if (f == null)
                  ExcludeSemantics(child: Icon(Icons.add_circle_rounded, color: c.brand, size: 26))
                else
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          AmountText(
                            f.balance.abs(),
                            style: LdType.amount,
                            direction: w!.dir,
                            showSign: !f.balance.isZero,
                            colorAmount: true,
                          ),
                          Text(w.word, style: LdType.micro.copyWith(color: color)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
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
