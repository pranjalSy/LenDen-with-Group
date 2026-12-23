import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/features/contacts/ui/ledger_screen.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/features/groups/ui/group_detail_screen.dart';
import 'package:lenden/features/home/ui/home_screen.dart';
import 'package:lenden/features/lenden/ui/lenden_form_screen.dart';
import 'package:lenden/shared/widgets/entry_list.dart';
import 'package:lenden/shared/widgets/splash_view.dart';

import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show addLent, openApp, settle;

void main() {
  testWidgets('Home moves in a piece per frame after unlocking, then holds still', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    await addLent(t, amount: '100', name: 'Amit');
    // Lock, then unlock.
    env.now = env.now.add(const Duration(hours: 1));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    env.now = env.now.add(const Duration(hours: 1));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t);
    expect(find.text('Enter your PIN'), findsOneWidget);
    env.container(t).read(lockProvider.notifier).unlock();
    var seen = 0;
    var most = 0;
    for (var i = 0; i < 40; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 16));
      final n = find.descendant(of: find.byType(HomeScreen), matching: find.byType(EntryTile)).evaluate().length;
      most = n - seen > most ? n - seen : most;
      seen = n;
    }
    expect(seen, 2);
    expect(most, 1, reason: 'never two entries in one frame');
    await settle(t);
    expect(find.bySemanticsLabel('₹400'), findsWidgets);
    expect(find.textContaining('400', findRichText: true), findsWidgets, reason: 'one text run again');
    await env.done(t);
  });

  testWidgets('a friend slides in from the right while Home drifts left; a form comes from below', (t) async {
    phone(t);
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    double homeX() => t.getTopLeft(find.byType(HomeScreen, skipOffstage: false)).dx;

    await t.tap(find.byType(EntryTile));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(t.getTopLeft(find.byType(LedgerScreen)).dx, greaterThan(20));
    expect(homeX(), lessThan(-10));
    await settle(t);
    expect(t.getTopLeft(find.byType(LedgerScreen)).dx, 0);
    await t.tap(find.bySemanticsLabel('Back'));
    await settle(t);
    expect(homeX(), 0);

    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('You gave'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(t.getTopLeft(find.byType(LendenFormScreen)).dy, greaterThan(20));
    expect(homeX(), 0, reason: 'a form does not push Home aside');
    await settle(t);
    await env.done(t);
  });

  testWidgets('moments have their own vibration, and none has a sound', (t) async {
    phone(t);
    final felt = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add((call.arguments as String).split('.').last);
      if (call.method == 'SystemSound.play') felt.add('sound');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final env = await openApp(t);
    await addLent(t, amount: '300', name: 'Priya');
    expect(felt, containsAllInOrder(<String>['lightImpact', 'mediumImpact']), reason: 'the + menu, then saved');
    await t.drag(find.byType(EntryTile), const Offset(-120, 0));
    await t.pumpAndSettle();
    felt.clear();
    await t.tap(find.text('Delete'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Undo'));
    await settle(t);
    expect(felt.where((f) => f != 'sound'), <String>['mediumImpact', 'lightImpact']);
    await env.done(t);
  });

  testWidgets('Groups never says "No groups yet" before the groups are read; pages open filled', (t) async {
    phone(t);
    final env = await openApp(
      t,
      seed: (db) => db
          .into(db.groups)
          .insert(GroupsCompanion.insert(id: 'g', name: 'Goa', iconKind: 'emoji', iconValue: '🏠', createdAt: 1, updatedAt: 1)),
    );
    await t.tap(find.bySemanticsLabel('Groups'));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(find.text('No groups yet'), findsNothing, reason: 'frame $i');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    }
    expect(find.text('Goa'), findsOneWidget);

    await t.tap(find.text('Goa'));
    for (var i = 0; i < 30; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      await t.pump(const Duration(milliseconds: 16));
      final page = find.byType(GroupDetailScreen);
      if (page.evaluate().isEmpty) continue;
      expect(find.descendant(of: page, matching: find.text('Goa')), findsOneWidget, reason: 'frame $i');
    }
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    await settle(t);
    await env.done(t);
  });

  testWidgets('the splash is still until it leaves, then is gone', (t) async {
    final leave = AnimationController(vsync: t, duration: const Duration(milliseconds: 500));
    addTearDown(leave.dispose);
    await t.pumpWidget(SplashView(leave: leave, toLock: true));
    final fades = find.byType(FadeTransition);
    List<double> shown() => t.widgetList<FadeTransition>(fades).map((f) => f.opacity.value).toList();
    expect(shown(), everyElement(1));
    leave.value = 1;
    await t.pump();
    expect(shown(), everyElement(0));
  });
}
