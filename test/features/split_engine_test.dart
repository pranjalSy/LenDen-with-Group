import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/features/split/logic/split_engine.dart';

/// TRD "Split engine" test cases 1–12 (₹; U = user, R/P/N/A = Rahul, Priya,
/// Neha, Amit), then a few more rules from the PRD.
void main() {
  Money rs(num rupees) => Money((rupees * 100).round());
  Money share(SplitState s, String? id) => s.participant(id)!.share;
  Matcher splitError(SplitErrorKind k) => throwsA(isA<SplitError>().having((e) => e.kind, 'kind', k));

  SplitState case1() => SplitState.start(total: rs(1000), friendIds: <String>['R', 'P', 'N', 'A']);
  SplitState case3() => case1().setShare('R', rs(210));

  test('1. ₹1000 between five: ₹200 each', () {
    final s = case1();
    for (final id in <String?>[null, 'R', 'P', 'N', 'A']) {
      expect(share(s, id), rs(200));
    }
    expect(s.total, rs(1000));
    expect(s.friendsTotal, rs(800));
  });

  test('2. ₹1000 between three: the extra paisa goes to the user', () {
    final s = SplitState.start(total: rs(1000), friendIds: <String>['R', 'P']);
    expect(share(s, null), rs(333.34));
    expect(share(s, 'R'), rs(333.33));
    expect(share(s, 'P'), rs(333.33));
  });

  test("3. Rahul's share typed ₹210: total ₹1010, others stay ₹200", () {
    final s = case3();
    expect(s.total, rs(1010));
    expect(share(s, 'R'), rs(210));
    expect(s.participant('R')!.locked, isTrue);
    for (final id in <String?>[null, 'P', 'N', 'A']) {
      expect(share(s, id), rs(200));
    }
  });

  test('4. Then Amit unticked: total stays, Rahul stays, the rest share ₹800', () {
    final s = case3().setIncluded('A', false);
    expect(s.total, rs(1010));
    expect(share(s, 'R'), rs(210));
    expect(share(s, null), rs(266.68));
    expect(share(s, 'P'), rs(266.66));
    expect(share(s, 'N'), rs(266.66));
    expect(share(s, 'A'), Money.zero);
  });

  test("5. Rahul's lock tapped: back to ₹200, total ₹1000", () {
    final s = case3().unlock('R');
    expect(share(s, 'R'), rs(200));
    expect(s.participant('R')!.locked, isFalse);
    expect(s.total, rs(1000));
  });

  test('6. Total below the typed shares is an error', () {
    expect(() => case3().setTotal(rs(150)), splitError(SplitErrorKind.totalBelowLocked));
  });

  test('7. User unticked, ₹900 between three friends', () {
    final s = SplitState.start(total: rs(900), friendIds: <String>['R', 'P', 'N'], userIncluded: false);
    expect(share(s, 'R'), rs(300));
    expect(share(s, 'P'), rs(300));
    expect(share(s, 'N'), rs(300));
    expect(share(s, null), Money.zero);
    expect(s.friendsTotal, rs(900));
  });

  test('8. User unticked, ₹1000: the extra paisa goes to the first friend', () {
    final s = SplitState.start(total: rs(1000), friendIds: <String>['R', 'P', 'N'], userIncluded: false);
    expect(share(s, 'R'), rs(333.34));
    expect(share(s, 'P'), rs(333.33));
    expect(share(s, 'N'), rs(333.33));
  });

  test('9. Every ticked share typed: the total is their sum and read-only', () {
    final s = SplitState.start(total: rs(1000), friendIds: <String>['R', 'P'])
        .setIncluded('P', false)
        .setShare(null, rs(300))
        .setShare('R', rs(250));
    expect(s.total, rs(550));
    expect(s.totalEditable, isFalse);
    expect(() => s.setTotal(rs(600)), splitError(SplitErrorKind.totalReadOnly));
  });

  test("10. PRD example: group, Amit unticked, ₹800, Neha's share ₹350", () {
    final s = SplitState.start(total: rs(800), friendIds: <String>[])
        .chooseGroup(<String>['R', 'P', 'N', 'A'])
        .setIncluded('A', false)
        .setShare('N', rs(350));
    expect(s.total, rs(950));
    expect(share(s, null), rs(200));
    expect(share(s, 'R'), rs(200));
    expect(share(s, 'P'), rs(200));
    expect(share(s, 'N'), rs(350));
    expect(s.friendsTotal, rs(750));
  });

  test('11. ₹0.02 between three: someone would get 0', () {
    expect(
      () => SplitState.start(total: rs(0.02), friendIds: <String>['R', 'P']),
      splitError(SplitErrorKind.shareTooSmall),
    );
  });

  test('12. Only the user ticked: no friend to save with', () {
    final s = SplitState.start(total: rs(500), friendIds: <String>['R']).setIncluded('R', false);
    expect(share(s, null), rs(500));
    expect(s.checkForSave, splitError(SplitErrorKind.noFriendSelected));
  });

  group('more PRD rules', () {
    test('ticking someone back splits again; typed shares stay', () {
      final s = case3().setIncluded('A', false).setIncluded('A', true);
      expect(s.total, rs(1010));
      expect(share(s, 'R'), rs(210));
      expect(share(s, 'A'), rs(200));
    });

    test('a new total keeps typed shares and splits the rest', () {
      final s = case3().setTotal(rs(1210));
      expect(share(s, 'R'), rs(210));
      expect(share(s, 'P'), rs(250));
    });

    test('Split equally drops every typed share', () {
      final s = case3().splitEqually();
      expect(s.participants.any((p) => p.locked), isFalse);
      expect(share(s, 'R'), rs(202));
      expect(s.total, rs(1010));
    });

    test('unticking someone with a typed share drops the lock and the share', () {
      final s = case3().setIncluded('R', false);
      expect(s.participant('R')!.locked, isFalse);
      expect(share(s, 'R'), Money.zero);
      expect(share(s, 'P'), rs(252.50));
    });

    test('a saved group ticks its members, adds new ones, clears locks', () {
      final s = SplitState.start(total: rs(600), friendIds: <String>['R', 'X'])
          .setShare('X', rs(100))
          .chooseGroup(<String>['R', 'P']);
      expect(s.participant('X')!.included, isFalse);
      expect(s.participant('P')!.included, isTrue);
      expect(s.participants.any((p) => p.locked), isFalse);
      expect(s.user.included, isTrue);
      expect(s.total, rs(500), reason: "X's ₹100 replaced their ₹200");
      expect(share(s, 'P'), rs(166.66));
      expect(share(s, null), rs(166.68));
    });

    test('Add someone: in the split, shares again', () {
      final s = SplitState.start(total: rs(900), friendIds: <String>['R']).addPerson('Z');
      expect(share(s, 'Z'), rs(300));
      expect(s.friendCount, 2);
    });

    test('a new bill can start at 0, but not be saved; a typed 0 share is refused at once', () {
      final s = SplitState.start(total: Money.zero, friendIds: <String>['R']);
      expect(share(s, 'R'), Money.zero);
      expect(s.checkForSave, splitError(SplitErrorKind.totalNotPositive));
      expect(() => case1().setShare('R', Money.zero), splitError(SplitErrorKind.shareTooSmall));
    });
  });
}
