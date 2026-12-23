import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/shared/widgets/entry_list.dart';
import 'package:lenden/shared/widgets/press_scale.dart';
import 'package:lenden/shared/widgets/rise_in.dart';

import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show addLent, openApp, settle;

void main() {
  Finder tile() => find.byType(EntryTile);

  /// Lets the database answer, then draws one frame.
  Future<void> answer(WidgetTester t) async {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }

  testWidgets('a deleted entry closes its place, and Undo opens it again', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    await addLent(t, amount: '100', name: 'Amit');
    expect(tile(), findsNWidgets(2));
    final lower = t.getTopLeft(tile().last).dy;

    await t.drag(tile().first, const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await answer(t);
    await t.pump(const Duration(milliseconds: 100));
    expect(tile(), findsNWidgets(2), reason: 'still closing');
    final mid = t.getTopLeft(tile().last).dy;
    expect(mid, lessThan(lower));
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(tile(), findsOneWidget);
    expect(t.getTopLeft(tile()).dy, lessThan(mid));

    await t.tap(find.text('Undo'));
    await answer(t);
    expect(tile(), findsNWidgets(2));
    await t.pump(const Duration(milliseconds: 60));
    // The two entries share a time here, so either may be the restored one.
    double place(Finder f) => t.getSize(find.ancestor(of: f, matching: find.byType(ClipRect)).first).height;
    final now = <double>[place(tile().first), place(tile().last)]..sort();
    expect(now.first, lessThan(now.last * 0.9), reason: 'still opening');
    await settle(t);
    expect(t.getTopLeft(tile().last).dy, moreOrLessEquals(lower, epsilon: 0.5));
    await t.pump(const Duration(seconds: 3));
    await env.done(t);
  });

  testWidgets('another month slides in, without a flash of "No entries"', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    await t.tap(find.bySemanticsLabel('Previous period'));
    await t.pump();
    expect(tile(), findsOneWidget, reason: 'the old month stays until the new one is read');
    await settle(t);
    expect(tile(), findsNothing);

    final rest = <double>[];
    await t.tap(find.bySemanticsLabel('Next period'));
    for (var i = 0; i < 12; i++) {
      await answer(t);
      await t.pump(const Duration(milliseconds: 40));
      if (tile().evaluate().isNotEmpty) rest.add(t.getTopLeft(tile()).dx);
    }
    expect(rest.first, greaterThan(rest.last), reason: 'a later month comes from the right');
    await settle(t);
    await env.done(t);
  });

  testWidgets('with animations off, entries change at once', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pump();
    await t.drag(tile(), const Offset(-120, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await answer(t);
    await t.pump();
    expect(tile(), findsNothing);
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    await env.done(t);
  });

  testWidgets('a short list that cannot scroll keeps its tiles full size', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    for (final r in t.renderObjectList<RenderRiseIn>(find.byType(RiseIn))) {
      expect(r.scale, 1);
    }
    await env.done(t);
  });

  testWidgets('a pressed entry shrinks a little, and a tap still opens it', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    final width = t.getSize(tile()).width;
    double drawn() =>
        t.getTopRight(find.descendant(of: tile(), matching: find.byType(InkWell))).dx -
        t.getTopLeft(find.descendant(of: tile(), matching: find.byType(InkWell))).dx;
    final g = await t.startGesture(t.getCenter(tile()));
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 150));
    expect(drawn(), moreOrLessEquals(width * PressScale.pressed, epsilon: 0.5));
    await g.up();
    await settle(t);
    expect(find.text('Settle up'), findsOneWidget);
    await env.done(t);
  });
}
