import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/features/contacts/data/phone_contacts.dart';
import 'package:lenden/shared/widgets/rise_in.dart';

import '../helpers.dart';
import 'group_form_test.dart' show phone;
import 'lenden_flow_test.dart' show openApp, settle;

/// Phone contacts that answer only when told to, like a slow phone.
class SlowContacts extends FakeContacts {
  SlowContacts() : super(access: ContactsAccess.granted);

  final Completer<List<PhoneContact>> answer = Completer<List<PhoneContact>>();

  @override
  Future<List<PhoneContact>> load() => answer.future;
}

/// How many times the app asked Android to close it.
List<MethodCall> watchExit(WidgetTester t) {
  final calls = <MethodCall>[];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemNavigator.pop') calls.add(call);
    return null;
  });
  addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  const hint = 'Press back again to exit';

  testWidgets('Home: back asks first, a second back leaves', (t) async {
    final exits = watchExit(t);
    final env = await openApp(t);
    await back(t);
    expect(find.text(hint), findsOneWidget);
    expect(exits, isEmpty);
    await back(t);
    expect(exits, hasLength(1));
    await env.done(t);
  });

  testWidgets('Home: two backs far apart do not leave', (t) async {
    final exits = watchExit(t);
    final env = await openApp(t);
    await back(t);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await back(t);
    expect(exits, isEmpty);
    expect(find.text(hint), findsOneWidget);
    await env.done(t);
  });

  testWidgets('Android always asks the app about back, also after a tab change', (t) async {
    final told = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') told.add(call.arguments);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.pumpWidget(const SizedBox());
    final env = await openApp(t);
    for (final tab in <String>['Contacts', 'Groups', 'Settings', 'Home', 'Contacts']) {
      await t.tap(find.bySemanticsLabel(tab));
      await settle(t);
    }
    expect(told, isNotEmpty);
    expect(told, everyElement(true));
    await env.done(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('back closes the menu, a form and a tab, one at a time', (t) async {
    final exits = watchExit(t);
    final env = await openApp(t);
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    await back(t);
    expect(find.bySemanticsLabel('Add'), findsOneWidget, reason: 'the menu closed');
    expect(find.text('See your phone contacts here'), findsOneWidget, reason: 'still on Contacts');

    await t.tap(find.bySemanticsLabel('Add'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('You gave'));
    await t.pumpAndSettle();
    await back(t);
    await t.pumpAndSettle();
    expect(find.text('Lent money'), findsNothing);
    expect(find.text('See your phone contacts here'), findsOneWidget, reason: 'the form closed, not the tab');

    await back(t);
    await t.pumpAndSettle();
    expect(find.text('LenDen'), findsOneWidget, reason: 'a tab goes back to Home');
    expect(find.text(hint), findsNothing);
    expect(exits, isEmpty);
    await env.done(t);
  });

  testWidgets('back with the keyboard open only closes the keyboard', (t) async {
    final exits = watchExit(t);
    final env = await openApp(t);
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    await t.showKeyboard(find.byType(TextField).first);
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    await back(t);
    expect(t.testTextInput.isVisible, isFalse);
    expect(find.text('See your phone contacts here'), findsOneWidget, reason: 'still on Contacts');
    expect(exits, isEmpty);
    await env.done(t);
  });

  testWidgets('while contacts load there is no "No friends yet" and no permission card', (t) async {
    final slow = SlowContacts();
    final env = await openApp(t, before: (e) => e.contacts = slow);
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    expect(find.text('No friends yet'), findsNothing);
    expect(find.text('See your phone contacts here'), findsNothing);
    slow.answer.complete(const <PhoneContact>[
      PhoneContact(id: '1', name: 'Kavya Nair', phones: <String>['99876 21450']),
    ]);
    await settle(t);
    expect(find.text('Kavya Nair'), findsOneWidget);
    await env.done(t);
  });

  testWidgets('Contacts is built behind Home, never more than a few lines in a frame', (t) async {
    phone(t);
    final env = await openApp(t, before: (e) {
      e.contacts.access = ContactsAccess.granted;
      e.contacts.contacts = <PhoneContact>[
        for (var i = 10; i < 70; i++) PhoneContact(id: '$i', name: 'Asha $i', phones: <String>['99876 214$i']),
      ];
    });
    int tiles() => find.byType(RiseIn, skipOffstage: false).evaluate().length;
    var last = tiles();
    for (var i = 0; i < 60; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 40));
      expect(tiles() - last, lessThanOrEqualTo(3));
      last = tiles();
    }
    expect(last, greaterThan(8), reason: 'ready before the tab is opened');
    await t.tap(find.bySemanticsLabel('Contacts'));
    await t.pump();
    expect(find.text('Asha 10'), findsOneWidget, reason: 'in view on the very first frame');
    await settle(t);
    await env.done(t);
  });

  testWidgets('Settings is built behind Home, whole on its first frame in view', (t) async {
    phone(t);
    final env = await openApp(t);
    expect(find.text('Change PIN', skipOffstage: false), findsNothing);
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(milliseconds: 40));
    }
    await t.tap(find.bySemanticsLabel('Settings'));
    await t.pump();
    expect(find.text('Change PIN'), findsOneWidget);
    expect(find.text('Glass level'), findsOneWidget);
    await settle(t);
    await env.done(t);
  });

  testWidgets('contact tiles grow as they come up, and the last one ends full size', (t) async {
    phone(t);
    final env = await openApp(t, before: (e) {
      e.contacts.access = ContactsAccess.granted;
      e.contacts.contacts = <PhoneContact>[
        for (var i = 10; i < 70; i++) PhoneContact(id: '$i', name: 'Asha $i', phones: <String>['99876 214$i']),
      ];
    });
    await t.tap(find.bySemanticsLabel('Contacts'));
    await settle(t);
    List<double> scales() => t.renderObjectList<RenderRiseIn>(find.byType(RiseIn)).map((r) => r.scale).toList();
    expect(scales().first, 1, reason: 'full size up the screen');
    expect(scales().last, lessThan(1), reason: 'smaller at the bottom edge');
    expect(find.byType(RiseIn).evaluate().length, lessThan(30), reason: 'only tiles near the screen are built');

    await t.scrollUntilVisible(find.text('Asha 69'), 400, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(scales().last, closeTo(1, 0.01));
    await t.tap(find.text('Asha 69'));
    await settle(t);
    expect(find.text('Lent money'), findsOneWidget);
    await env.done(t);
  });
}
