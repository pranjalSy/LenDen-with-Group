import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/app.dart';
import 'package:lenden/core/db/database.dart';
import 'package:lenden/core/db/db_providers.dart';
import 'package:lenden/core/security/biometrics.dart';
import 'package:lenden/core/security/secret_hasher.dart';
import 'package:lenden/core/security/secret_store.dart';
import 'package:lenden/core/security/security_providers.dart';
import 'package:lenden/core/settings/app_settings.dart';
import 'package:lenden/features/contacts/data/phone_contacts.dart';
import 'package:lenden/features/contacts/logic/contacts_providers.dart';
import 'package:lenden/features/import_export/logic/backup_providers.dart';
import 'package:lenden/features/lock/logic/lock_logic.dart';

/// Fast stand-in for Argon2id.
class FakeHasher implements SecretHasher {
  @override
  Future<List<int>> hash(String secret, List<int> salt) async => <int>[...utf8.encode(secret), ...salt];
}

class FakeBiometrics implements Biometrics {
  FakeBiometrics({this.available = true, this.succeed = true});

  bool available;
  bool succeed;
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return succeed;
  }
}

/// Phone contacts for tests.
class FakeContacts implements PhoneContactsSource {
  FakeContacts({this.access = ContactsAccess.notAsked, this.onRequest = ContactsAccess.granted});

  ContactsAccess access;

  /// What the Android prompt answers.
  ContactsAccess onRequest;
  List<PhoneContact> contacts = <PhoneContact>[];
  int settingsOpened = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Future<ContactsAccess> status() async => access;

  @override
  Future<ContactsAccess> request() async => access = onRequest;

  @override
  Future<List<PhoneContact>> load() async => contacts;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Stream<void> get changes => _changes.stream;
}

/// Files in and out for tests: shared files are kept, picks return [toPick].
class FakeBackupFiles implements BackupFiles {
  final List<(String name, String text)> shared = <(String, String)>[];
  String? toPick;

  @override
  Future<void> share(String name, String text, String mime) async => shared.add((name, text));

  final List<(String name, List<int> bytes)> sharedBytes = <(String, List<int>)>[];

  @override
  Future<void> shareBytes(String name, List<int> bytes, String mime) async => sharedBytes.add((name, bytes));

  @override
  Future<String?> pickCsv() async => toPick;
}

/// Everything a widget test of the whole app needs.
class TestEnv {
  TestEnv({this.settings = const AppSettings(), bool fingerprint = true})
      : db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true)),
        store = MemorySecretStore(),
        bio = FakeBiometrics(available: fingerprint) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  final AppDatabase db;
  final MemorySecretStore store;
  final FakeBiometrics bio;
  final FakeContacts contacts = FakeContacts();
  final FakeBackupFiles files = FakeBackupFiles();
  final AppSettings settings;
  DateTime now = DateTime(2026, 12, 15, 10);
  int resets = 0;

  Widget app() => ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          initialSettingsProvider.overrideWithValue(settings),
          secretStoreProvider.overrideWithValue(store),
          secretHasherProvider.overrideWithValue(FakeHasher()),
          biometricsProvider.overrideWithValue(bio),
          clockProvider.overrideWithValue(() => now),
          appResetProvider.overrideWithValue(() async => resets++),
          phoneContactsSourceProvider.overrideWithValue(contacts),
          backupFilesProvider.overrideWithValue(files),
        ],
        child: const LenDenApp(),
      );

  ProviderContainer container(WidgetTester t) => ProviderScope.containerOf(t.element(find.byType(LenDenApp)));

  /// Unmounts the app so Drift streams and timers stop inside the test.
  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 1));
    await db.close();
  }
}

/// Settings of someone who finished onboarding.
const AppSettings onboarded = AppSettings(
  userName: 'Aarav',
  securityQuestion: "Your first school's name",
  onboardingDone: true,
);

/// Types a PIN on the app's keypad.
Future<void> typePin(WidgetTester t, String pin) async {
  for (final d in pin.split('')) {
    await t.tap(find.bySemanticsLabel(d));
    await t.pump();
  }
  await t.pump(const Duration(milliseconds: 200));
  await t.pumpAndSettle();
}
