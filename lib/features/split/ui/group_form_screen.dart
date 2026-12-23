import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/dates.dart';
import '../../../core/money/money.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/amount_text.dart';
import '../../../shared/widgets/date_sheet.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../../../shared/widgets/text_dialog.dart';
import '../../groups/data/groups_repository.dart';
import '../../groups/logic/groups_providers.dart';
import '../../groups/ui/group_icon.dart';
import '../../lenden/data/lenden_repository.dart';
import '../../lenden/logic/lenden_providers.dart';
import '../../lenden/ui/friend_picker.dart';
import '../data/bills_repository.dart';
import '../logic/split_engine.dart';
import '../logic/split_providers.dart';

/// Split a bill (screen 5): the total you paid, an optional title, the group
/// (or none), the date, then who is in it. Every change goes through the
/// split engine; the form only shows its state. [billId] edits a saved bill.
class GroupFormScreen extends ConsumerStatefulWidget {
  const GroupFormScreen({super.key, this.groupId, this.billId});

  final String? groupId;
  final String? billId;

  @override
  ConsumerState<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends ConsumerState<GroupFormScreen> {
  final _total = TextEditingController();
  final _title = TextEditingController();
  final _note = TextEditingController();
  SplitState _split = SplitState.start(total: Money.zero, friendIds: const <String>[]);
  late DateTime _date = LdDates.day(ref.read(clockProvider)());
  String? _groupId;
  final List<NewBillFriend> _newFriends = <NewBillFriend>[];
  String? _error;
  bool _loading = false;
  bool _saving = false;

  /// Saved: the button shows its tick, then the form closes.
  bool _done = false;

  bool get _editing => widget.billId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      _loading = true;
      _loadBill();
    } else if (widget.groupId != null) {
      _useGroup(widget.groupId);
    }
  }

  Future<void> _loadBill() async {
    final b = await ref.read(billsRepositoryProvider).loadBill(widget.billId!);
    if (!mounted) return;
    if (b == null) {
      context.pop();
      return;
    }
    setState(() {
      _split = b.split;
      _title.text = b.title ?? '';
      _note.text = b.note ?? '';
      _date = b.date;
      _groupId = b.row.groupId;
      _syncTotal();
      _loading = false;
    });
  }

  @override
  void dispose() {
    _total.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Shows the engine's total in the field (after a share or a tick moved it).
  void _syncTotal() {
    final text = _split.total.isZero ? '' : ref.read(moneyFormatterProvider).number(_split.total).replaceAll(',', '');
    if (_total.text != text) _total.text = text;
  }

  String _message(SplitError e) {
    final fmt = ref.read(moneyFormatterProvider);
    final locked = _split.participants.where((p) => p.included && p.locked).fold(Money.zero, (a, p) => a + p.share);
    return switch (e.kind) {
      SplitErrorKind.totalBelowLocked => "The total can't be less than the edited shares (${fmt.format(locked)}).",
      SplitErrorKind.shareTooSmall => "That's too little to split. Everyone ticked needs at least ${fmt.format(const Money(1))}.",
      SplitErrorKind.noFriendSelected => 'Tick at least one friend.',
      SplitErrorKind.totalNotPositive => 'Enter the total you paid.',
      SplitErrorKind.totalReadOnly => 'Every share is edited, so the total is their sum.',
    };
  }

  /// Runs one engine action; on an error keeps the old split and says why.
  void _apply(SplitState Function(SplitState s) action, {bool syncTotal = true}) {
    try {
      final next = action(_split);
      setState(() {
        _split = next;
        _error = null;
        if (syncTotal) _syncTotal();
      });
    } on SplitError catch (e) {
      setState(() => _error = _message(e));
    }
  }

  void _onTotalTyped(String text) {
    final parsed = text.trim().isEmpty ? const MoneyParse.ok(Money.zero) : Money.parse(text);
    if (parsed.value == null) {
      setState(() => _error = 'Enter a valid amount, like 950 or 99.50.');
      return;
    }
    if (parsed.value! > Money.maxEntry) {
      setState(() => _error = 'The most for one bill is ${ref.read(moneyFormatterProvider).format(Money.maxEntry)}.');
      return;
    }
    _apply((s) => s.setTotal(parsed.value!), syncTotal: false);
  }

  Future<void> _useGroup(String? id) async {
    if (id == null) {
      setState(() => _groupId = null);
      return;
    }
    final g = await ref.read(groupsRepositoryProvider).group(id);
    if (g == null || !mounted) return;
    _groupId = id;
    _apply((s) => s.chooseGroup(<String>[for (final m in g.members) m.id]));
  }

  Future<void> _pickGroup() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final groups = ref.read(groupsProvider).value ?? const <GroupSummary>[];
    final c = context.ld;
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: c.sheet,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ld.radiusSheet))),
      builder: (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.all(Ld.space4), children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(Ld.space2, 0, Ld.space2, Ld.space3),
          child: Semantics(header: true, child: Text('Group', style: LdType.headline.copyWith(color: c.text))),
        ),
        ListTile(
          leading: Icon(Icons.do_not_disturb_alt_rounded, color: c.textSecondary),
          title: Text('None', style: LdType.rowTitle.copyWith(color: c.text)),
          subtitle: const Text('Pick people yourself'),
          onTap: () => Navigator.pop(context, ''),
        ),
        for (final g in groups)
          ListTile(
            leading: GroupIcon(kind: g.iconKind, value: g.iconValue, size: 40),
            title: Text(g.name, style: LdType.rowTitle.copyWith(color: c.text)),
            subtitle: Text('${g.people} people'),
            onTap: () => Navigator.pop(context, g.id),
          ),
      ]),
    );
    if (picked == null || !mounted) return;
    await _useGroup(picked.isEmpty ? null : picked);
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final d = await showDateSheet(
      context,
      initial: _date,
      now: ref.read(clockProvider)(),
      mondayFirst: ref.read(appSettingsProvider).weekStartsMonday,
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  Future<void> _addSomeone() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final p = await showFriendPicker(context, title: 'Add to this bill');
    if (p == null || !mounted) return;
    String id;
    if (p.friend != null) {
      id = p.friend!.id;
    } else {
      final same = _newFriends.where((f) => f.name.toLowerCase() == p.newName!.toLowerCase());
      if (same.isNotEmpty) {
        id = same.first.tempId;
      } else {
        id = '${NewBillFriend.prefix}${p.newName}';
        _newFriends.add(NewBillFriend(tempId: id, name: p.newName!, phone: p.phone));
      }
    }
    _apply((s) => s.addPerson(id));
  }

  Future<void> _editShare(Participant p, String name) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final fmt = ref.read(moneyFormatterProvider);
    final typed = await showTextDialog(
      context,
      title: p.isUser ? 'Your share' : "$name's share",
      action: 'Set',
      initial: fmt.number(p.share).replaceAll(',', ''),
      prefix: fmt.symbol,
      number: true,
    );
    if (typed == null || !mounted) return;
    final parsed = Money.parseEntry(typed);
    if (parsed.value == null) {
      setState(() => _error = 'Enter a share more than 0, like 200 or 99.50.');
      return;
    }
    _apply((s) => s.setShare(p.personId, parsed.value!));
  }

  Future<void> _save() async {
    try {
      _split.checkForSave();
    } on SplitError catch (e) {
      setState(() => _error = _message(e));
      return;
    }
    if (_error != null) return;
    setState(() => _saving = true);
    try {
      await ref.read(billsRepositoryProvider).saveBill(BillDraft(
            id: widget.billId,
            split: _split,
            date: _date,
            title: _title.text,
            note: _note.text,
            groupId: _groupId,
            newFriends: _newFriends.where((f) => _split.participant(f.tempId)?.included ?? false).toList(),
          ));
      if (mounted) setState(() => _done = true);
    } on SplitError catch (e) {
      setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final now = ref.watch(clockProvider)();
    final friends = {for (final f in ref.watch(friendsProvider).value ?? const <Friend>[]) f.id: f};
    final groups = ref.watch(groupsProvider).value ?? const <GroupSummary>[];
    final group = groups.where((g) => g.id == _groupId).firstOrNull;
    String nameOf(String? id) {
      if (id == null) return 'You';
      if (NewBillFriend.isTemp(id)) return id.substring(NewBillFriend.prefix.length);
      return friends[id]?.name ?? 'Friend';
    }

    final get = _split.friendsTotal;
    final n = _split.friendCount;

    return Scaffold(
      body: SafeArea(
        child: Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, 0),
            child: Row(children: <Widget>[
              LdIconButton(icon: Icons.close_rounded, label: 'Close', onTap: () => context.pop()),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(_editing ? 'Edit bill' : 'Split a bill',
                      textAlign: TextAlign.center, style: LdType.headline.copyWith(color: c.text)),
                ),
              ),
              const SizedBox(width: 44),
            ]),
          ),
          Expanded(
            child: _loading
                ? const SizedBox.shrink()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space5, Ld.space5, Ld.space5),
                    children: <Widget>[
                      _label(c, 'Total'),
                      TextField(
                        controller: _total,
                        autofocus: !_editing && widget.groupId == null,
                        readOnly: !_split.totalEditable,
                        onChanged: _onTotalTyped,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                          LengthLimitingTextInputFormatter(16),
                        ],
                        style: LdType.hero.copyWith(color: c.text),
                        cursorColor: c.brand,
                        decoration: InputDecoration(
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space1),
                            child: Text(fmt.symbol,
                                style: LdType.hero.copyWith(color: c.textSecondary, fontSize: LdType.hero.fontSize! * 0.6)),
                          ),
                          prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                          hintText: '0',
                          hintStyle: LdType.hero.copyWith(color: c.textTertiary),
                          filled: true,
                          fillColor: c.surface3,
                          contentPadding: const EdgeInsets.all(Ld.space4),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(Ld.radiusCard), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(Ld.radiusCard),
                            borderSide: BorderSide(color: c.brand, width: 2),
                          ),
                        ),
                      ),
                      const SizedBox(height: Ld.space2),
                      if (_error != null)
                        Row(children: <Widget>[
                          Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
                          const SizedBox(width: Ld.space1),
                          Expanded(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(_error!, style: LdType.caption.copyWith(color: c.danger)),
                            ),
                          ),
                        ])
                      else
                        Text(
                          _split.totalEditable
                              ? 'You paid. Edit a share below and only the total changes.'
                              : 'Every share is edited, so the total is their sum.',
                          style: LdType.caption.copyWith(color: c.textSecondary),
                        ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Title', optional: true),
                      _box(c, _title, 'Like Dinner or Movie night', BillsRepository.maxTitle),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Group'),
                      _PickRow(
                        leading: group == null
                            ? Icon(Icons.groups_rounded, color: c.textSecondary)
                            : GroupIcon(kind: group.iconKind, value: group.iconValue, size: 36),
                        title: group?.name ?? 'None',
                        subtitle: group == null
                            ? (groups.isEmpty ? 'No saved groups yet' : 'Tap to pick a group')
                            : '${group.people} people · tap to pick another or none',
                        semanticLabel: 'Group: ${group?.name ?? 'none'}',
                        onTap: _pickGroup,
                      ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Date'),
                      _PickRow(
                        leading: Icon(Icons.calendar_today_rounded, color: c.textSecondary, size: 22),
                        title: LdDates.dayLabel(_date, now),
                        subtitle: LdDates.full(_date),
                        semanticLabel: 'Date: ${LdDates.full(_date)}',
                        onTap: _pickDate,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Ld.space1, Ld.space6, 0, Ld.space2),
                        child: Row(children: <Widget>[
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text('Split between', style: LdType.headline.copyWith(color: c.text)),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _apply((s) => s.splitEqually()),
                            style: TextButton.styleFrom(foregroundColor: c.brand),
                            child: const Text('Split equally'),
                          ),
                        ]),
                      ),
                      LdCard(
                        child: Column(children: <Widget>[
                          for (final p in _split.participants) ...<Widget>[
                            _PersonRow(
                              p: p,
                              name: nameOf(p.personId),
                              userGetsLeftover: p.isUser,
                              onTick: () => _apply((s) => s.setIncluded(p.personId, !p.included)),
                              onShare: p.included ? () => _editShare(p, nameOf(p.personId)) : null,
                              onUnlock: p.locked ? () => _apply((s) => s.unlock(p.personId)) : null,
                            ),
                            Divider(height: 1, indent: 64, color: c.hairline),
                          ],
                          Semantics(
                            container: true,
                            button: true,
                            child: InkWell(
                              onTap: _addSomeone,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
                                child: Row(children: <Widget>[
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(color: c.brandTint, shape: BoxShape.circle),
                                    child: Icon(Icons.person_add_alt_1_rounded, color: c.brand, size: 18),
                                  ),
                                  const SizedBox(width: Ld.space3),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                                      Text('Add someone', style: LdType.rowTitle.copyWith(color: c.text)),
                                      Text('Only for this bill', style: LdType.caption.copyWith(color: c.textSecondary)),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: Ld.space3),
                      LdCard(
                        padding: const EdgeInsets.all(Ld.space4),
                        child: Row(children: <Widget>[
                          Expanded(
                            child: Text(
                              n == 0 ? 'No friend ticked yet' : "You'll get from $n ${n == 1 ? 'friend' : 'friends'}",
                              style: LdType.label.copyWith(color: c.text),
                            ),
                          ),
                          AmountText(get,
                              style: LdType.amount,
                              direction: get.isZero ? MoneyDirection.neutral : MoneyDirection.get,
                              showSign: true,
                              colorAmount: true),
                        ]),
                      ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Note', optional: true),
                      _box(c, _note, 'Add a note', BillsRepository.maxNote, lines: 3),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space2, Ld.space5, Ld.space4),
            child: PrimaryButton(
              label: get.isZero ? 'Save bill' : "Save bill · You'll get ${fmt.format(get)}",
              busy: _saving,
              done: _done,
              onDone: () => context.pop(),
              onPressed: _loading ? null : _save,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _label(LdColors c, String text, {bool optional = false}) => Padding(
        padding: const EdgeInsets.only(bottom: Ld.space2),
        child: Text.rich(TextSpan(children: <InlineSpan>[
          TextSpan(text: text, style: LdType.label.copyWith(color: c.textSecondary)),
          if (optional) TextSpan(text: ' (optional)', style: LdType.caption.copyWith(color: c.textTertiary)),
        ])),
      );

  Widget _box(LdColors c, TextEditingController ctl, String hint, int max, {int lines = 1}) => TextField(
        controller: ctl,
        maxLength: max,
        minLines: lines,
        maxLines: lines,
        textCapitalization: TextCapitalization.sentences,
        style: LdType.body.copyWith(color: c.text),
        cursorColor: c.brand,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: LdType.body.copyWith(color: c.textTertiary),
          filled: true,
          fillColor: c.surface3,
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: 16),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Ld.radiusChip), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Ld.radiusChip),
            borderSide: BorderSide(color: c.brand, width: 2),
          ),
        ),
      );
}

class _PersonRow extends ConsumerWidget {
  const _PersonRow({
    required this.p,
    required this.name,
    required this.userGetsLeftover,
    required this.onTick,
    this.onShare,
    this.onUnlock,
  });

  final Participant p;
  final String name;
  final bool userGetsLeftover;
  final VoidCallback onTick;
  final VoidCallback? onShare;
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final sub = !p.included
        ? 'Not in this bill'
        : (p.locked ? 'Edited · tap lock to reset' : (userGetsLeftover ? 'Gets the leftover paisa' : null));
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(left: Ld.space2, right: Ld.space3),
        child: Row(children: <Widget>[
          Semantics(
            checked: p.included,
            label: p.isUser ? 'You in this bill' : '$name in this bill',
            onTap: onTick,
            excludeSemantics: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTick,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: p.included ? c.brand : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.included ? c.brand : c.borderControl, width: 2),
                    ),
                    child: p.included ? Icon(Icons.check_rounded, size: 16, color: c.onBrand) : null,
                  ),
                ),
              ),
            ),
          ),
          Avatar(name: p.isUser ? 'Me' : name, size: 36),
          const SizedBox(width: Ld.space3),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Ld.space3),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(p.isUser ? 'You' : name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: LdType.rowTitle.copyWith(color: c.text)),
                if (sub != null)
                  Text(sub,
                      style: (p.locked ? LdType.micro : LdType.caption).copyWith(color: c.textSecondary)),
              ]),
            ),
          ),
          if (onUnlock != null)
            IconButton(
              tooltip: 'Reset ${p.isUser ? 'your' : "$name's"} share',
              onPressed: onUnlock,
              icon: Icon(Icons.lock_rounded, size: 18, color: c.textSecondary),
            ),
          Semantics(
            button: onShare != null,
            label: p.included
                ? '${p.isUser ? 'Your' : "$name's"} share ${fmt.format(p.share)}, change'
                : '$name not in this bill',
            onTap: onShare,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(Ld.radiusChip),
              onTap: onShare,
              child: Container(
                constraints: const BoxConstraints(minWidth: 72, minHeight: 40),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: Ld.space2),
                decoration: p.included
                    ? BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(Ld.radiusChip))
                    : null,
                child: p.included
                    ? AmountText(p.share, style: LdType.amount)
                    : Text('—', style: LdType.amount.copyWith(color: c.textTertiary)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.leading,
    required this.title,
    required this.semanticLabel,
    required this.onTap,
    this.subtitle,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Semantics(
      button: true,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: c.surface3,
        borderRadius: BorderRadius.circular(Ld.radiusChip),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space3),
            child: Row(children: <Widget>[
              SizedBox(width: 40, child: Center(child: leading)),
              const SizedBox(width: Ld.space3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(title, style: LdType.rowTitle.copyWith(color: c.text)),
                  if (subtitle != null) Text(subtitle!, style: LdType.caption.copyWith(color: c.textSecondary)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textTertiary),
            ]),
          ),
        ),
      ),
    );
  }
}
