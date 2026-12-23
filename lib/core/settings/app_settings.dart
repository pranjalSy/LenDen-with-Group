import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import '../db/db_providers.dart';
import '../money/money_format.dart';

/// How the floating nav bar is drawn (PRD "Glass level").
enum GlassLevel {
  /// Blurred, see-through glass (default).
  frosted,

  /// One opaque colour, no blur.
  solid,
}

/// User preferences, stored as key/value rows in the settings table.
/// Secrets (PIN, answer, DB key) are never here.
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.currencyCode = 'INR',
    this.numberStyle = NumberStyle.indian,
    this.userName = '',
    this.securityQuestion = '',
    this.biometricEnabled = false,
    this.onboardingDone = false,
    this.weekStartsMonday = true,
    this.glassLevel = GlassLevel.frosted,
  });

  final ThemeMode themeMode;
  final String currencyCode;
  final NumberStyle numberStyle;
  final String userName;
  final String securityQuestion;
  final bool biometricEnabled;
  final bool onboardingDone;

  /// Calendars start the week on Monday (default) or Sunday (PRD Feature 6).
  final bool weekStartsMonday;

  /// What the user picked; [solidGlassProvider] can still force Solid.
  final GlassLevel glassLevel;

  // Keys from the TRD.
  static const kTheme = 'theme';
  static const kCurrency = 'currency_code';
  static const kNumberFormat = 'number_format';
  static const kUserName = 'user_name';
  static const kQuestion = 'security_question';
  static const kBiometric = 'biometric_enabled';
  static const kOnboardingDone = 'onboarding_done';
  static const kWeekStart = 'week_start';
  static const kGlassLevel = 'glass_level';

  factory AppSettings.fromMap(Map<String, String> m) => AppSettings(
        themeMode: switch (m[kTheme]) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        currencyCode: m[kCurrency] ?? 'INR',
        numberStyle: m[kNumberFormat] == 'international' ? NumberStyle.international : NumberStyle.indian,
        userName: m[kUserName] ?? '',
        securityQuestion: m[kQuestion] ?? '',
        biometricEnabled: m[kBiometric] == 'true',
        onboardingDone: m[kOnboardingDone] == 'true',
        weekStartsMonday: m[kWeekStart] != 'sunday',
        glassLevel: m[kGlassLevel] == 'solid' ? GlassLevel.solid : GlassLevel.frosted,
      );

  Map<String, String> toMap() => <String, String>{
        kTheme: themeMode.name,
        kCurrency: currencyCode,
        kNumberFormat: numberStyle.name,
        kUserName: userName,
        kQuestion: securityQuestion,
        kBiometric: '$biometricEnabled',
        kOnboardingDone: '$onboardingDone',
        kWeekStart: weekStartsMonday ? 'monday' : 'sunday',
        kGlassLevel: glassLevel.name,
      };

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? currencyCode,
    NumberStyle? numberStyle,
    String? userName,
    String? securityQuestion,
    bool? biometricEnabled,
    bool? onboardingDone,
    bool? weekStartsMonday,
    GlassLevel? glassLevel,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        currencyCode: currencyCode ?? this.currencyCode,
        numberStyle: numberStyle ?? this.numberStyle,
        userName: userName ?? this.userName,
        securityQuestion: securityQuestion ?? this.securityQuestion,
        biometricEnabled: biometricEnabled ?? this.biometricEnabled,
        onboardingDone: onboardingDone ?? this.onboardingDone,
        weekStartsMonday: weekStartsMonday ?? this.weekStartsMonday,
        glassLevel: glassLevel ?? this.glassLevel,
      );
}

/// Reads and writes the settings table.
class SettingsRepository {
  SettingsRepository(this.db);

  final AppDatabase db;

  Future<AppSettings> load() async {
    final rows = await db.select(db.settings).get();
    return AppSettings.fromMap(<String, String>{for (final r in rows) r.key: r.value});
  }

  Future<void> save(AppSettings s) => db.batch((b) {
        for (final e in s.toMap().entries) {
          b.insert(db.settings, SettingsCompanion.insert(key: e.key, value: e.value), mode: InsertMode.insertOrReplace);
        }
      });
}

/// The settings read at startup (main overrides it; tests too).
final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  /// Changes settings in memory at once and writes them to the database.
  Future<void> update(AppSettings Function(AppSettings s) change) async {
    state = change(state);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setThemeMode(ThemeMode mode) => update((s) => s.copyWith(themeMode: mode));
  Future<void> setCurrency(String code) => update((s) => s.copyWith(currencyCode: code));
  Future<void> setNumberStyle(NumberStyle style) => update((s) => s.copyWith(numberStyle: style));
  Future<void> setWeekStartsMonday(bool monday) => update((s) => s.copyWith(weekStartsMonday: monday));
  Future<void> setGlassLevel(GlassLevel level) => update((s) => s.copyWith(glassLevel: level));
  Future<void> setUserName(String name) => update((s) => s.copyWith(userName: name));
  Future<void> setSecurityQuestion(String q) => update((s) => s.copyWith(securityQuestion: q));
  Future<void> setBiometric(bool on) => update((s) => s.copyWith(biometricEnabled: on));
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

/// True on phones where blur is too heavy (Android 9 or lower, low RAM):
/// glass is always Solid there. Read once at startup (bootstrap overrides it).
final solidGlassProvider = Provider<bool>((ref) => false);

/// The formatter for the current currency and number style.
final moneyFormatterProvider = Provider<MoneyFormatter>((ref) {
  final s = ref.watch(appSettingsProvider);
  return MoneyFormatter(style: s.numberStyle, currencyCode: s.currencyCode);
});
