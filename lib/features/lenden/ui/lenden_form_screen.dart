import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/dates.dart';
import '../../../core/money/money.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/date_sheet.dart';
import '../../../shared/widgets/entry_list.dart';
import '../../../shared/widgets/ld_card.dart';
import '../../../shared/widgets/step_frame.dart';
import '../data/lenden_repository.dart';
import '../logic/lenden_providers.dart';
import 'friend_picker.dart';

/// Lent money / Borrowed money (screens 9 and 10), for a new entry or to edit
/// one ([entryId]). [personId] pre-picks the friend (from their ledger).
class LendenFormScreen extends ConsumerStatefulWidget {
  const LendenFormScreen({
    super.key,
    this.type = EntryType.gave,
    this.personId,
    this.entryId,
    this.newName,
    this.newPhone,
  });

  final EntryType type;
  final String? personId;

  /// A phone contact who isn't a friend yet (from the Contacts tab).
  final String? newName;
  final String? newPhone;
  final String? entryId;

  @override
  ConsumerState<LendenFormScreen> createState() => _LendenFormScreenState();
}

class _LendenFormScreenState extends ConsumerState<LendenFormScreen> {
  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _note = TextEditingController();
  late EntryType _type = widget.type;
  late DateTime _date = LdDates.day(ref.read(clockProvider)());
  PickedFriend? _friend;
  String? _amountError;
  String? _friendError;
  bool _saving = false;

  /// Saved: the button shows its tick, then the form closes.
  bool _done = false;
  bool _loading = false;

  bool get _editing => widget.entryId != null;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() => _amountError = null));
    if (_editing) {
      _loading = true;
      _load();
    } else if (widget.personId != null) {
      _preselect(widget.personId!);
    } else if (widget.newName != null) {
      _friend = PickedFriend.newName(widget.newName!, phone: widget.newPhone);
    }
  }

  Future<void> _preselect(String id) async {
    final f = await ref.read(lendenRepositoryProvider).watchFriend(id).first;
    if (mounted && f != null) setState(() => _friend = PickedFriend.existing(f));
  }

  Future<void> _load() async {
    final repo = ref.read(lendenRepositoryProvider);
    final row = await repo.entry(widget.entryId!);
    if (!mounted) return;
    if (row == null) {
      context.pop();
      return;
    }
    final f = await repo.watchFriend(row.personId).first;
    final fmt = ref.read(moneyFormatterProvider);
    if (!mounted) return;
    setState(() {
      _type = row.type == 'gave' ? EntryType.gave : EntryType.took;
      _amount.text = fmt.number(Money(row.amountPaise)).replaceAll(',', '');
      _title.text = row.title ?? '';
      _note.text = row.note ?? '';
      _date = LdDates.fromDb(row.date);
      if (f != null) _friend = PickedFriend.existing(f);
      _loading = false;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Money? get _money => Money.parseEntry(_amount.text).value;

  String _amountMessage(MoneyParseError e) {
    final fmt = ref.read(moneyFormatterProvider);
    return switch (e) {
      MoneyParseError.empty => 'Enter an amount.',
      MoneyParseError.invalid => 'Enter a valid amount, like 250 or 99.50.',
      MoneyParseError.tooManyDecimals => 'Use at most 2 digits after the point.',
      MoneyParseError.tooSmall => 'The amount must be more than 0.',
      MoneyParseError.tooLarge => 'The most for one entry is ${fmt.format(Money.maxEntry)}.',
    };
  }

  Future<void> _pickFriend() async {
    // Unfocus the field first (this also clears the route's focus memory),
    // or the keyboard comes back when the sheet closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final p = await showFriendPicker(context, title: _type == EntryType.gave ? 'Lent to' : 'Borrowed from');
    if (p != null && mounted) {
      setState(() {
        _friend = p;
        _friendError = null;
      });
    }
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

  Future<void> _save() async {
    final parsed = Money.parseEntry(_amount.text);
    setState(() {
      _amountError = parsed.error == null ? null : _amountMessage(parsed.error!);
      _friendError = _friend == null ? 'Pick who this is with.' : null;
    });
    if (parsed.value == null || _friend == null) return;
    final draft = EntryDraft(
      type: _type,
      amount: parsed.value!,
      date: _date,
      personId: _friend!.friend?.id,
      newName: _friend!.newName,
      newPhone: _friend!.newName == null ? null : _friend!.phone,
      title: _title.text,
      note: _note.text,
    );
    final repo = ref.read(lendenRepositoryProvider);
    if (!_editing && await repo.isLikelyDoubleTap(draft)) {
      if (!mounted) return;
      final again = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('This entry was just added'),
          content: const Text('Add it again?'),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add again')),
          ],
        ),
      );
      if (again != true || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      if (_editing) {
        await repo.updateEntry(widget.entryId!, draft);
      } else {
        await repo.addEntry(draft);
      }
      if (mounted) setState(() => _done = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final fmt = ref.watch(moneyFormatterProvider);
    final gave = _type == EntryType.gave;
    final dirColor = gave ? c.get : c.owe;
    final money = _money;
    final first = _friend?.name.split(' ').first;
    final now = ref.watch(clockProvider)();

    String? dirLine;
    if (money != null && first != null) {
      dirLine = gave ? '$first will owe you ${fmt.format(money)}' : "You'll owe $first ${fmt.format(money)}";
    }
    var button = 'Save';
    if (money != null && first != null) {
      button = gave ? 'Save · $first owes you ${fmt.format(money)}' : 'Save · You owe $first ${fmt.format(money)}';
    }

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
                  child: Text(
                    _editing ? 'Edit entry' : (gave ? 'Lent money' : 'Borrowed money'),
                    textAlign: TextAlign.center,
                    style: LdType.headline.copyWith(color: c.text),
                  ),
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
                      _Segment(
                        gave: gave,
                        onChanged: (g) => setState(() => _type = g ? EntryType.gave : EntryType.took),
                      ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Amount'),
                      _AmountField(
                        controller: _amount,
                        symbol: fmt.symbol,
                        autofocus: !_editing,
                        error: _amountError != null,
                        accent: dirColor,
                      ),
                      if (_amountError != null)
                        _error(c, _amountError!)
                      else if (dirLine != null)
                        Padding(
                          padding: const EdgeInsets.only(top: Ld.space2),
                          child: Row(children: <Widget>[
                            Icon(gave ? Icons.south_west_rounded : Icons.north_east_rounded, size: 16, color: dirColor),
                            const SizedBox(width: Ld.space1),
                            Expanded(child: Text(dirLine, style: LdType.caption.copyWith(color: dirColor))),
                          ]),
                        ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Title', optional: true),
                      _TextBox(controller: _title, hint: 'Like Dinner or Rent', maxLength: LendenRepository.maxTitle, accent: dirColor),
                      const SizedBox(height: Ld.space5),
                      _label(c, gave ? 'Lent to' : 'Borrowed from'),
                      _PickRow(
                        leading: _friend == null
                            ? Icon(Icons.person_add_alt_1_rounded, color: c.textSecondary)
                            : Avatar(name: _friend!.name),
                        title: _friend?.name ?? 'Pick a friend',
                        subtitle: _friend == null ? null : (_friend!.phone ?? (_friend!.newName != null ? 'New friend' : null)),
                        muted: _friend == null,
                        error: _friendError != null,
                        semanticLabel: _friend == null
                            ? '${gave ? 'Lent to' : 'Borrowed from'}: pick a friend'
                            : '${gave ? 'Lent to' : 'Borrowed from'}: ${_friend!.name}',
                        onTap: _pickFriend,
                      ),
                      if (_friendError != null) _error(c, _friendError!),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Date'),
                      _PickRow(
                        leading: Icon(Icons.calendar_today_rounded, color: c.textSecondary, size: 22),
                        title: LdDates.dayLabel(_date, now),
                        subtitle: LdDates.full(_date),
                        semanticLabel: 'Date: ${LdDates.full(_date)}',
                        onTap: _pickDate,
                      ),
                      const SizedBox(height: Ld.space5),
                      _label(c, 'Note', optional: true),
                      _TextBox(controller: _note, hint: 'Add a note', maxLength: LendenRepository.maxNote, lines: 3, accent: dirColor),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space2, Ld.space5, Ld.space4),
            child: PrimaryButton(
              label: button,
              onPressed: _loading ? null : _save,
              busy: _saving,
              done: _done,
              onDone: () => context.pop(),
              color: dirColor,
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

  Widget _error(LdColors c, String text) => Padding(
        padding: const EdgeInsets.only(top: Ld.space2),
        child: Row(children: <Widget>[
          Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
          const SizedBox(width: Ld.space1),
          Expanded(
            child: Semantics(liveRegion: true, child: Text(text, style: LdType.caption.copyWith(color: c.danger))),
          ),
        ]),
      );
}

class _Segment extends StatelessWidget {
  const _Segment({required this.gave, required this.onChanged});

  final bool gave;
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
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(Ld.radiusFull),
                  boxShadow: on
                      ? <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 1))]
                      : null,
                ),
                child: Text(label, style: LdType.label.copyWith(color: on ? c.text : c.textSecondary)),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(Ld.radiusFull)),
      child: Row(children: <Widget>[part('Lent', gave, true), part('Borrowed', !gave, false)]),
    );
  }
}

class _AmountField extends StatelessWidget {
  const _AmountField({
    required this.controller,
    required this.symbol,
    required this.autofocus,
    required this.error,
    required this.accent,
  });

  final TextEditingController controller;
  final String symbol;
  final bool autofocus;
  final bool error;

  /// Lent (get) or Borrowed (owe) colour for the cursor and focus border.
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    OutlineInputBorder border(Color color, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Ld.radiusCard),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: color, width: w),
        );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(16)],
      style: LdType.hero.copyWith(color: c.text),
      cursorColor: accent,
      decoration: InputDecoration(
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: Ld.space4, right: Ld.space1),
          child: Text(symbol, style: LdType.hero.copyWith(color: c.textSecondary, fontSize: LdType.hero.fontSize! * 0.6)),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        hintText: '0',
        hintStyle: LdType.hero.copyWith(color: c.textTertiary),
        filled: true,
        fillColor: c.surface3,
        contentPadding: const EdgeInsets.symmetric(horizontal: Ld.space4, vertical: Ld.space4),
        border: border(accent, 0),
        enabledBorder: border(c.danger, error ? 2 : 0),
        focusedBorder: border(error ? c.danger : accent, 2),
      ),
    );
  }
}

class _TextBox extends StatelessWidget {
  const _TextBox({
    required this.controller,
    required this.hint,
    required this.maxLength,
    required this.accent,
    this.lines = 1,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final int lines;

  /// Cursor and focus border colour, as for the amount.
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return TextField(
      controller: controller,
      maxLength: maxLength,
      minLines: lines,
      maxLines: lines,
      textCapitalization: TextCapitalization.sentences,
      style: LdType.body.copyWith(color: c.text),
      cursorColor: accent,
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
          borderSide: BorderSide(color: accent, width: 2),
        ),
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
    this.muted = false,
    this.error = false,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool muted;
  final bool error;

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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ld.radiusChip),
          side: error ? BorderSide(color: c.danger, width: 2) : BorderSide.none,
        ),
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
                  Text(title, style: LdType.rowTitle.copyWith(color: muted ? c.textSecondary : c.text)),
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
