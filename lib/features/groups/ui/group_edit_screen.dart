import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/ui/friend_picker.dart';
import '../data/groups_repository.dart';
import '../logic/groups_providers.dart';
import 'group_icon.dart';

/// New group / Edit group (screen 8): pick an emoji or icon, name it, add
/// people from contacts or by name, remove anyone. The user is always in.
class GroupEditScreen extends ConsumerStatefulWidget {
  const GroupEditScreen({super.key, this.groupId});

  final String? groupId;

  @override
  ConsumerState<GroupEditScreen> createState() => _GroupEditScreenState();
}

class _GroupEditScreenState extends ConsumerState<GroupEditScreen> {
  final _name = TextEditingController();
  String _iconKind = 'emoji';
  String _iconValue = kGroupEmojis.first;
  bool _icons = false;
  final List<MemberDraft> _members = <MemberDraft>[];
  String? _nameError;
  String? _membersError;
  bool _loading = false;
  bool _saving = false;

  bool get _editing => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    final g = await ref.read(groupsRepositoryProvider).group(widget.groupId!);
    if (!mounted) return;
    if (g == null) {
      context.pop();
      return;
    }
    setState(() {
      _name.text = g.row.name;
      _iconKind = g.row.iconKind;
      _iconValue = g.row.iconValue;
      _icons = g.row.iconKind == 'symbol';
      _members
        ..clear()
        ..addAll(g.members.map((f) => MemberDraft.existing(f.id, f.name, phone: f.phone)));
      _loading = false;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _addPeople() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final p = await showFriendPicker(context, title: 'Add to group');
    if (p == null || !mounted) return;
    final draft = p.friend != null
        ? MemberDraft.existing(p.friend!.id, p.friend!.name, phone: p.friend!.phone)
        : MemberDraft.newFriend(p.newName!, phone: p.phone);
    final dup = _members.any(
      (m) =>
          (draft.personId != null && m.personId == draft.personId) || m.name.toLowerCase() == draft.name.toLowerCase(),
    );
    setState(() {
      if (!dup) _members.add(draft);
      _membersError = null;
    });
  }

  Future<void> _customEmoji() async {
    final ctl = TextEditingController();
    final e = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Any emoji'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 32),
          decoration: const InputDecoration(hintText: '🙂'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, ctl.text.trim()), child: const Text('Use it')),
        ],
      ),
    );
    ctl.dispose();
    if (e == null || e.isEmpty || !mounted) return;
    // Keep only the first character as the user sees it (an emoji can be
    // several code units).
    setState(() {
      _iconKind = 'emoji';
      _iconValue = e.characters.first;
    });
  }

  Future<void> _save() async {
    final name = LendenRepository.cleanName(_name.text);
    setState(() {
      _nameError = name.isEmpty ? 'Give the group a name.' : null;
      _membersError = _members.isEmpty ? 'Add at least one friend.' : null;
    });
    if (_nameError != null || _membersError != null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(groupsRepositoryProvider)
          .saveGroup(id: widget.groupId, name: name, iconKind: _iconKind, iconValue: _iconValue, members: _members);
      if (mounted) context.pop();
    } on DuplicateNameError {
      setState(() => _nameError = 'You already have a group called $name.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final c = context.ld;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${_name.text.trim()}?'),
        content: const Text("Its bills stay in each friend's ledger."),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: c.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(groupsRepositoryProvider).deleteGroup(widget.groupId!);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, 0),
              child: Row(
                children: <Widget>[
                  LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => context.pop()),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        _editing ? 'Edit group' : 'New group',
                        textAlign: TextAlign.center,
                        style: LdType.headline.copyWith(color: c.text),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loading || _saving ? null : _save,
                    style: TextButton.styleFrom(foregroundColor: c.brand, minimumSize: const Size(44, 44)),
                    child: Text('Save', style: LdType.label.copyWith(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space5, Ld.space5, Ld.space8),
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            GroupIcon(kind: _iconKind, value: _iconValue, size: 64),
                            const SizedBox(width: Ld.space4),
                            Expanded(
                              child: _Segment(icons: _icons, onChanged: (v) => setState(() => _icons = v)),
                            ),
                          ],
                        ),
                        const SizedBox(height: Ld.space4),
                        _icons ? _symbolGrid(c) : _emojiGrid(c),
                        const SizedBox(height: Ld.space5),
                        LdTextField(
                          label: 'Group name',
                          controller: _name,
                          hint: 'Like College gang or Flatmates',
                          maxLength: GroupsRepository.maxName,
                          textCapitalization: TextCapitalization.words,
                          error: _nameError,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, Ld.space1, Ld.space3),
                          child: Row(
                            children: <Widget>[
                              Semantics(
                                header: true,
                                child: Text('Members', style: LdType.headline.copyWith(color: c.text)),
                              ),
                              const Spacer(),
                              Text('${_members.length + 1}', style: LdType.caption.copyWith(color: c.textSecondary)),
                            ],
                          ),
                        ),
                        LdCard(
                          child: Column(
                            children: <Widget>[
                              _MemberRow(
                                leading: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
                                  child: Icon(Icons.person_add_alt_1_rounded, color: c.brand, size: 20),
                                ),
                                title: 'Add people',
                                subtitle: 'From contacts or by name',
                                onTap: _addPeople,
                              ),
                              Divider(height: 1, indent: 68, color: c.hairline),
                              _MemberRow(
                                leading: const Avatar(name: 'Me'),
                                title: 'You',
                                subtitle: 'Always in the group',
                              ),
                              for (final m in _members) ...<Widget>[
                                Divider(height: 1, indent: 68, color: c.hairline),
                                _MemberRow(
                                  leading: Avatar(name: m.name),
                                  title: m.name,
                                  subtitle: m.phone ?? (m.newName ? 'New friend' : null),
                                  onRemove: () => setState(() => _members.remove(m)),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_membersError != null)
                          Padding(
                            padding: const EdgeInsets.only(top: Ld.space2),
                            child: Row(
                              children: <Widget>[
                                Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
                                const SizedBox(width: Ld.space1),
                                Expanded(
                                  child: Text(_membersError!, style: LdType.caption.copyWith(color: c.danger)),
                                ),
                              ],
                            ),
                          ),
                        if (_editing) ...<Widget>[
                          const SizedBox(height: Ld.space6),
                          SecondaryButton(label: 'Delete group', danger: true, onPressed: _delete),
                          const SizedBox(height: Ld.space2),
                          Text(
                            "Deleting the group keeps its bills in each friend's ledger.",
                            textAlign: TextAlign.center,
                            style: LdType.caption.copyWith(color: c.textSecondary),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emojiGrid(LdColors c) {
    return Wrap(
      spacing: Ld.space2,
      runSpacing: Ld.space2,
      children: <Widget>[
        for (final e in kGroupEmojis)
          _Pick(
            on: _iconKind == 'emoji' && _iconValue == e,
            label: 'Emoji $e',
            onTap: () => setState(() {
              _iconKind = 'emoji';
              _iconValue = e;
            }),
            child: Text(e, style: const TextStyle(fontSize: 24, height: 1)),
          ),
        _Pick(
          on: _iconKind == 'emoji' && !kGroupEmojis.contains(_iconValue),
          label: 'Any emoji',
          onTap: _customEmoji,
          child: Icon(Icons.add_reaction_rounded, color: c.textSecondary),
        ),
      ],
    );
  }

  Widget _symbolGrid(LdColors c) {
    return Wrap(
      spacing: Ld.space2,
      runSpacing: Ld.space2,
      children: <Widget>[
        for (final e in kGroupSymbols.entries)
          _Pick(
            on: _iconKind == 'symbol' && _iconValue == e.key,
            label: 'Icon ${e.key.replaceAll('_', ' ')}',
            onTap: () => setState(() {
              _iconKind = 'symbol';
              _iconValue = e.key;
            }),
            child: Icon(e.value, color: c.text),
          ),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.icons, required this.onChanged});

  final bool icons;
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
            height: 36,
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
      child: Row(children: <Widget>[part('Emoji', !icons, false), part('Icons', icons, true)]),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick({required this.on, required this.label, required this.onTap, required this.child});

  final bool on;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: on ? c.brandTint : c.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ld.radiusChip),
          side: on ? BorderSide(color: c.brand, width: 2) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Ld.radiusChip),
          onTap: onTap,
          child: SizedBox(width: 48, height: 48, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.leading, required this.title, this.subtitle, this.onTap, this.onRemove});

  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      container: true,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Ld.sizeRow),
          child: Padding(
            padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space2),
            child: Row(
              children: <Widget>[
                leading,
                const SizedBox(width: Ld.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LdType.rowTitle.copyWith(color: c.text),
                      ),
                      if (subtitle != null) Text(subtitle!, style: LdType.caption.copyWith(color: c.textSecondary)),
                    ],
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove $title',
                    onPressed: onRemove,
                    icon: Icon(Icons.close_rounded, color: c.textSecondary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
