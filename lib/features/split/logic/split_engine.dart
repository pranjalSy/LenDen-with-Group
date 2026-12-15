import '../../../core/money/money.dart';

/// The Group split maths (TRD "Split engine", PRD Feature 2). Pure Dart, no
/// Flutter and no database: the Group form calls it after every change and
/// shows the state it returns. Every method returns a new [SplitState], or
/// throws [SplitError] and leaves the old state as it was.

/// Why a split can't be shown or saved.
enum SplitErrorKind {
  /// The total is less than the shares typed by hand.
  totalBelowLocked,

  /// Someone ticked would get 0 (the total is too small to share).
  shareTooSmall,

  /// Only the user is ticked: there is no one to split with.
  noFriendSelected,

  /// The total is 0.
  totalNotPositive,

  /// Every ticked share is typed by hand, so the total is their sum.
  totalReadOnly,
}

class SplitError implements Exception {
  const SplitError(this.kind);
  final SplitErrorKind kind;

  @override
  String toString() => 'SplitError(${kind.name})';
}

/// One person in the split. [personId] null is the user.
class Participant {
  const Participant({this.personId, this.included = true, this.locked = false, this.share = Money.zero});

  final String? personId;
  final bool included;

  /// A share typed by hand; it stays put when others change.
  final bool locked;

  /// What they owe for this bill; 0 when not ticked.
  final Money share;

  bool get isUser => personId == null;

  Participant copyWith({bool? included, bool? locked, Money? share}) => Participant(
        personId: personId,
        included: included ?? this.included,
        locked: locked ?? this.locked,
        share: share ?? this.share,
      );
}

class SplitState {
  /// Use [SplitState.start] or the actions; this one does no maths.
  const SplitState.raw({required this.total, required this.participants});

  /// A new bill: [total] split equally between the user (ticked unless
  /// [userIncluded] is false) and [friendIds], in that order.
  factory SplitState.start({required Money total, required List<String> friendIds, bool userIncluded = true}) {
    return SplitState.raw(total: total, participants: <Participant>[
      Participant(included: userIncluded),
      for (final id in friendIds) Participant(personId: id),
    ])._recompute();
  }

  final Money total;

  /// The user first, then friends in list order.
  final List<Participant> participants;

  Participant get user => participants.first;
  Iterable<Participant> get friends => participants.skip(1);
  Iterable<Participant> get includedFriends => friends.where((p) => p.included);

  /// What the user gets back: the sum of the ticked friends' shares.
  Money get friendsTotal => includedFriends.fold(Money.zero, (a, p) => a + p.share);
  int get friendCount => includedFriends.length;

  /// The total can be typed only while someone ticked has no typed share.
  bool get totalEditable => participants.any((p) => p.included && !p.locked);

  Participant? participant(String? personId) {
    for (final p in participants) {
      if (p.personId == personId) return p;
    }
    return null;
  }

  // ---- Actions -----------------------------------------------------------

  /// Total changed: locked shares stay, the rest is split again.
  SplitState setTotal(Money total) {
    if (!totalEditable) throw const SplitError(SplitErrorKind.totalReadOnly);
    return SplitState.raw(total: total, participants: participants)._recompute();
  }

  /// One person's share typed by hand: it locks, the total moves by the
  /// difference, and nobody else's share changes.
  SplitState setShare(String? personId, Money share) {
    final i = _index(personId);
    final p = participants[i];
    if (!p.included) throw StateError('Tick them before typing a share');
    if (!share.isPositive) throw const SplitError(SplitErrorKind.shareTooSmall);
    final list = [...participants]..[i] = p.copyWith(locked: true, share: share);
    return SplitState.raw(total: total - p.share + share, participants: list);
  }

  /// Tick or untick: the total stays and is split again. An unticked
  /// person loses their typed share.
  SplitState setIncluded(String? personId, bool included) {
    final i = _index(personId);
    final p = participants[i];
    if (p.included == included) return this;
    final list = [...participants]
      ..[i] = p.copyWith(included: included, locked: included ? p.locked : false, share: Money.zero);
    return SplitState.raw(total: total, participants: list)._recompute();
  }

  /// The lock is tapped: their share goes back to what the other unlocked
  /// people get (or stays, if there is no one), and the total follows.
  SplitState unlock(String? personId) {
    final i = _index(personId);
    final p = participants[i];
    if (!p.locked) return this;
    final others = <Participant>[
      for (var j = 0; j < participants.length; j++)
        if (j != i && participants[j].included && !participants[j].locked) participants[j],
    ];
    final share = others.isEmpty
        ? p.share
        : Money(others.fold(0, (a, o) => a + o.share.paise) ~/ others.length);
    final list = [...participants]..[i] = p.copyWith(locked: false, share: share);
    return SplitState.raw(total: total - p.share + share, participants: list);
  }

  /// "Split equally": every typed share goes back to equal.
  SplitState splitEqually() => SplitState.raw(
        total: total,
        participants: [for (final p in participants) p.copyWith(locked: false)],
      )._recompute();

  /// A saved group was picked: its members ticked (added if missing), the
  /// rest unticked, every lock gone, then split again. The user stays in.
  SplitState chooseGroup(List<String> memberIds) {
    final members = memberIds.toSet();
    final list = <Participant>[
      for (final p in participants)
        p.copyWith(included: p.isUser || members.contains(p.personId), locked: false, share: Money.zero),
      for (final id in memberIds)
        if (!participants.any((p) => p.personId == id)) Participant(personId: id),
    ];
    return SplitState.raw(total: total, participants: list)._recompute();
  }

  /// "Add someone" just for this bill: ticked, then split again.
  SplitState addPerson(String personId) {
    if (participants.any((p) => p.personId == personId)) return setIncluded(personId, true);
    return SplitState.raw(total: total, participants: [...participants, Participant(personId: personId)])
        ._recompute();
  }

  /// Checks before saving the bill.
  void checkForSave() {
    if (includedFriends.isEmpty) throw const SplitError(SplitErrorKind.noFriendSelected);
    if (!total.isPositive) throw const SplitError(SplitErrorKind.totalNotPositive);
    for (final p in participants) {
      if (p.included && !p.share.isPositive) throw const SplitError(SplitErrorKind.shareTooSmall);
    }
  }

  // ---- Maths ---------------------------------------------------------------

  int _index(String? personId) {
    final i = participants.indexWhere((p) => p.personId == personId);
    if (i < 0) throw ArgumentError.value(personId, 'personId', 'not in this split');
    return i;
  }

  /// Equal split of what the locked shares leave (TRD "Recompute"):
  /// R = total − locked; each unlocked ticked person gets R ~/ n, and the
  /// few paise left over go to the user if unlocked and ticked, else to the
  /// first such person.
  SplitState _recompute() {
    var locked = 0;
    final open = <int>[];
    for (var i = 0; i < participants.length; i++) {
      final p = participants[i];
      if (!p.included) continue;
      if (p.locked) {
        locked += p.share.paise;
      } else {
        open.add(i);
      }
    }
    final list = [
      for (final p in participants) p.included ? p : p.copyWith(locked: false, share: Money.zero),
    ];
    if (open.isEmpty) return SplitState.raw(total: Money(locked), participants: list);

    final rest = total.paise - locked;
    if (rest < 0) throw const SplitError(SplitErrorKind.totalBelowLocked);
    final base = rest ~/ open.length;
    final extra = rest - base * open.length;
    for (final i in open) {
      list[i] = list[i].copyWith(share: Money(base));
    }
    final gets = open.first; // The user is first in the list, so this is them when they're open.
    list[gets] = list[gets].copyWith(share: Money(base + extra));
    // A new bill starts at 0: that's fine until save. A real total too small
    // to give everyone a paisa is not.
    if (rest > 0 && list.any((p) => p.included && !p.share.isPositive)) {
      throw const SplitError(SplitErrorKind.shareTooSmall);
    }
    return SplitState.raw(total: total, participants: list);
  }
}
