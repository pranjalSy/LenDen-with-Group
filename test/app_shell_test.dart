import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:lenden/app.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/db/db_providers.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  setUp(() => db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)));
  tearDown(() => db.close());

  Widget app() => ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const LenDenApp(),
      );

  testWidgets('Home shows live totals from the database', (tester) async {
    const t = 1765800000000;
    await tester.runAsync(() async {
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'r', name: 'Rahul', createdAt: t, updatedAt: t));
      await db.into(db.persons).insert(PersonsCompanion.insert(id: 'p', name: 'Priya', createdAt: t, updatedAt: t));
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: 'e1', personId: 'r', type: 'gave', amountPaise: 120000, date: '2026-12-15', createdAt: t, updatedAt: t));
      await db.into(db.entries).insert(EntriesCompanion.insert(
          id: 'e2', personId: 'p', type: 'took', amountPaise: 35000, date: '2026-12-09', createdAt: t, updatedAt: t));
    });
    await tester.pumpWidget(app());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text("Overall, you'll get"), findsOneWidget);
    expect(find.bySemanticsLabel('₹850'), findsOneWidget);
    expect(find.text('from 1 friend'), findsOneWidget);
    expect(find.text('to 1 friend'), findsOneWidget);

    // Unmount so Drift's stream queries are cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('opens on Home and switches tabs from the nav bar', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('LenDen'), findsOneWidget);
    expect(find.textContaining('No entries in'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);

    // Number format switches Indian ↔ International across the app.
    expect(find.text('1,00,000'), findsOneWidget);
    await tester.tap(find.text('Number format'));
    await tester.pumpAndSettle();
    expect(find.text('100,000'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Groups'));
    await tester.pumpAndSettle();
    expect(find.text('No groups yet'), findsOneWidget);

    // Unmount so Drift's stream queries are cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('+ opens the menu and You gave opens the form', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Close menu'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('You gave'));
    await tester.pumpAndSettle();
    expect(find.text('Lent money'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    expect(find.text('LenDen'), findsOneWidget);

    // Unmount so Drift's stream queries are cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('dark theme uses OLED black', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    final context = tester.element(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor ?? Theme.of(context).scaffoldBackgroundColor, const Color(0xFF000000));

    // Unmount so Drift's stream queries are cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
