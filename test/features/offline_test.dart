import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/core/settings/app_settings.dart';
import 'package:lenden/features/online/network.dart';
import 'package:lenden/features/online/online_providers.dart';

import '../helpers.dart';
import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show settle;

class FakeNetwork implements NetworkSource {
  FakeNetwork(this.on);

  bool on;
  int opened = 0;
  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  void turn(bool value) => _changes.add(on = value);

  @override
  Stream<bool> get online async* {
    yield on;
    yield* _changes.stream;
  }

  @override
  Future<bool> check() async => on;

  @override
  Future<void> openSettings() async => opened++;
}

void main() {
  final popup = find.text('No internet connection');

  /// The app on its lock screen, with [net].
  Future<TestEnv> start(WidgetTester t, FakeNetwork net, {AppSettings settings = onboarded}) async {
    phone(t);
    final env = TestEnv(settings: settings);
    final app = env.app() as ProviderScope;
    await t.pumpWidget(
      ProviderScope(overrides: [...app.overrides, networkSourceProvider.overrideWithValue(net)], child: app.child),
    );
    await settle(t);
    return env;
  }

  Future<void> unlock(WidgetTester t, TestEnv env) async {
    env.container(t).read(lockProvider.notifier).unlock();
    await settle(t);
  }

  testWidgets('offline: the PIN first, then a popup that blocks the app until the internet is back', (t) async {
    final net = FakeNetwork(false);
    final env = await start(t, net);
    await t.pump(const Duration(seconds: 3));
    expect(popup, findsNothing, reason: 'the lock screen needs no internet');

    await unlock(t, env);
    await t.pump(OfflineBlock.grace);
    await t.pumpAndSettle();
    expect(popup, findsOneWidget);

    // Nothing behind it can be tapped or read out, and a tap outside does not close it.
    await t.tapAt(const Offset(200, 60));
    await t.tap(find.byIcon(Icons.settings_rounded), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(popup, findsOneWidget);
    expect(find.text('Theme'), findsNothing);
    expect(find.bySemanticsLabel('Settings'), findsNothing);

    await t.tap(find.text('Turn on internet'));
    expect(net.opened, 1);
    await t.tap(find.text('Check again'));
    await t.pumpAndSettle();
    expect(find.text('Still no internet.'), findsOneWidget);

    net.turn(true);
    await t.pumpAndSettle();
    expect(popup, findsNothing);
    await t.tap(find.bySemanticsLabel('Settings'));
    await settle(t);
    expect(find.text('Theme'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('a drop shorter than a change of network shows nothing', (t) async {
    final net = FakeNetwork(true);
    final env = await start(t, net);
    await unlock(t, env);
    net.turn(false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    net.turn(true);
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(popup, findsNothing);
    await env.done(t);
  });

  testWidgets('internet that comes back unannounced is noticed; what was open is still there', (t) async {
    final net = FakeNetwork(true);
    final env = await start(t, net);
    await unlock(t, env);
    await t.tap(find.bySemanticsLabel('Settings'));
    await settle(t);
    net.turn(false);
    await t.pump();
    await t.pump(OfflineBlock.grace);
    await t.pumpAndSettle();
    expect(popup, findsOneWidget);
    net.on = true;
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(popup, findsNothing);
    expect(find.text('Theme'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('back on the popup leaves the app and closes nothing behind it', (t) async {
    final net = FakeNetwork(true);
    final env = await start(t, net);
    await unlock(t, env);
    await t.tap(find.bySemanticsLabel('Settings'));
    await settle(t);
    net.turn(false);
    await t.pump();
    await t.pump(OfflineBlock.grace);
    await t.pumpAndSettle();
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    expect(calls, contains('SystemNavigator.pop'));
    expect(popup, findsOneWidget);
    net.turn(true);
    await t.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('first setup is not stopped', (t) async {
    final env = await start(t, FakeNetwork(false), settings: const AppSettings());
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(popup, findsNothing);
    expect(find.text('Get started'), findsOneWidget);
    await env.done(t);
  });
}
