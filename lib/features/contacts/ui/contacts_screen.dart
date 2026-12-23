import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/open_page.dart';
import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/grow_in_parts.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/rise_in.dart';
import '../../../shared/widgets/screen_scaffold.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../data/phone_contacts.dart';
import '../logic/contacts_providers.dart';
import 'contact_pick.dart';
import '../../../shared/widgets/amount_slot.dart';

/// Contacts tab (screen 3): a search bar that stays on top, Recent (5,
/// sideways), then friends and phone contacts A to Z. Without contacts
/// access a card asks for it; friends by name still work.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> with GrowInParts<ContactsScreen> {
  // The list lines, kept until the contacts or the search change, so that
  // other rebuilds don't sort through every contact again.
  List<ContactRow>? _itemsFrom;
  String _itemsQ = '';
  int _shownRows = 0;
  List<_Item> _items = const <_Item>[];

  /// Flat list for a lazy sliver: letter headers, then rows.
  void _buildItems(List<ContactRow> all) {
    if (identical(all, _itemsFrom) && _q == _itemsQ) return;
    _itemsFrom = all;
    _itemsQ = _q;
    final rows = all.where((r) => matchesSearch(_q, r.name, r.phone)).toList();
    final letters = <String>[for (final r in rows) _letter(r.name)];
    _shownRows = rows.length;
    _items = <_Item>[
      for (var i = 0; i < rows.length; i++) ...<_Item>[
        if (i == 0 || letters[i - 1] != letters[i]) _Item.letter(letters[i]),
        _Item.row(rows[i]),
      ],
    ];
  }

  /// Pieces: title, search bar, Recent, then one list line at a time, enough
  /// to fill a tall phone. After these, the whole list.
  static const int _lineParts = 3;

  @override
  int get allParts => _lineParts + 18;

  @override
  Duration get growDelay => const Duration(milliseconds: 100);

  /// Riverpod pauses [ref] in a tab that is not on screen, so behind Home the
  /// contacts arrive through the container instead.
  ProviderSubscription<bool>? _readySub;

  @override
  void onGrowStart() {
    _readySub = ProviderScope.containerOf(context, listen: false).listen(contactsReadyProvider, (_, _) {
      if (mounted && !shown) setState(() {});
    });
  }

  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _q = '';

  /// Height of the title row above the pinned search bar.
  static const double _titleExtent = Ld.space3 + 48;

  /// New search text: show results from the top. Without this the list kept
  /// the old scroll offset, so a shorter result list jumped and its first
  /// rows hid under the search bar. The search bar stays where it is.
  void _setQuery(String q) {
    setState(() => _q = q);
    if (!_scroll.hasClients) return;
    final top = _titleExtent.clamp(0.0, _scroll.position.maxScrollExtent);
    if (_scroll.offset > top) _scroll.jumpTo(top);
  }

  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Back from Android settings: the permission may have changed.
    _life = AppLifecycleListener(onResume: () => ref.invalidate(contactsAccessProvider));
  }

  @override
  void dispose() {
    _readySub?.close();
    _life.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _openFriend(Friend f) => openFriend(context, f.id);

  void _openRow(ContactRow r) {
    if (r.friend != null) {
      _openFriend(r.friend!);
    } else {
      startWithContact(context, ref, r.contact!);
    }
  }

  Future<void> _addByName() async {
    final id = await showDialog<String>(context: context, builder: (context) => const _AddFriendDialog());
    if (id != null && mounted) await openFriend(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    if (!started) return ColoredBox(color: c.bg);
    final access = ref.watch(contactsAccessProvider).value;
    final granted = access == ContactsAccess.granted;
    final cardHidden = ref.watch(contactsCardHiddenProvider);
    final recent = ref.watch(recentFriendsProvider).where((f) => matchesSearch(_q, f.name, f.phone)).toList();
    // Nothing until everything is read: no false "No friends yet", and no
    // short friends list that jumps when the phone's contacts arrive.
    final ready = ref.watch(contactsReadyProvider);
    final all = ready ? ref.watch(contactRowsProvider) : const <ContactRow>[];
    final bottom = MediaQuery.paddingOf(context).bottom;
    _buildItems(all);
    final items = _items;
    final lines = parts >= allParts ? items.length : (parts - _lineParts).clamp(0, items.length);
    if (parts < _lineParts || lines < items.length) grow();
    final format = ref.watch(moneyFormatterProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          controller: _scroll,
          // Dragging the list puts the keyboard away, so results aren't hidden.
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
            if (parts >= 1)
              SliverPersistentHeader(
                pinned: true,
                delegate: _SearchHeader(
                  color: c.bg,
                  child: _SearchField(
                    controller: _search,
                    hint: !ready ? 'Search' : (granted ? 'Search ${all.length} contacts' : 'Search friends'),
                    onChanged: (v) => _setQuery(v.trim()),
                    onClear: () {
                      _search.clear();
                      _setQuery('');
                    },
                  ),
                ),
              ),
            if (parts >= 2)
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
                    if (ready && all.isEmpty && (granted || cardHidden))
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
                    if (all.isNotEmpty) _Section(title: granted ? 'All contacts' : 'Friends', trailing: '$_shownRows'),
                    if (all.isNotEmpty && _shownRows == 0)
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
              padding: EdgeInsets.fromLTRB(Ld.space5, 0, Ld.space5, ScreenScaffold.navClearance + Ld.space14 + bottom),
              sliver: SliverList.builder(
                itemCount: lines,
                itemBuilder: (context, i) {
                  final it = items[i];
                  if (it.letter != null) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space3, 0, Ld.space2),
                      child: Text(it.letter!, style: LdType.label.copyWith(color: c.textSecondary)),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: Ld.spaceTile),
                    child: RiseIn(
                      child: _ContactRowTile(row: it.row!, format: format, onTap: () => _openRow(it.row!)),
                    ),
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

final RegExp _aToZ = RegExp('[A-Z]');

String _letter(String name) {
  final l = name.characters.first.toUpperCase();
  return _aToZ.hasMatch(l) ? l : '#';
}

class _Item {
  const _Item.letter(String this.letter) : row = null;
  const _Item.row(ContactRow this.row) : letter = null;

  final String? letter;
  final ContactRow? row;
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

/// One contact as its own tile. Hundreds of these pass by in a fast scroll,
/// so it is kept to few widgets: one box, one tap, no ripple; a press shrinks it.
class _ContactRowTile extends StatelessWidget {
  const _ContactRowTile({required this.row, required this.format, required this.onTap});

  final ContactRow row;
  final MoneyFormatter format;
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
    final label = <String>[
      row.name,
      ?row.phone,
      if (f == null)
        'add an entry'
      else if (f.balance.isZero)
        'Settled'
      else
        '${w!.word} ${format.format(f.balance.abs())}',
    ].join(', ');
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        builder: (onPress) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => onPress(true),
          onTapUp: (_) => onPress(false),
          onTapCancel: () => onPress(false),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: Ld.sizeRow),
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Ld.radiusCard),
              border: Border.all(color: c.hairline),
            ),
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
                  Icon(Icons.add_circle_rounded, color: c.brand, size: 26)
                else
                  AmountSlot(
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
