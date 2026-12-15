import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../money/money_format.dart';

/// User preferences that change how the whole app looks.
///
/// Kept in memory for now. Phase 2 stores them in the settings table
/// (keys: theme, currency_code, number_format, user_name, ...).
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.currencyCode = 'INR',
    this.numberStyle = NumberStyle.indian,
    this.userName = '',
  });

  final ThemeMode themeMode;
  final String currencyCode;
  final NumberStyle numberStyle;
  final String userName;

  AppSettings copyWith({ThemeMode? themeMode, String? currencyCode, NumberStyle? numberStyle, String? userName}) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        currencyCode: currencyCode ?? this.currencyCode,
        numberStyle: numberStyle ?? this.numberStyle,
        userName: userName ?? this.userName,
      );
}

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  void setThemeMode(ThemeMode mode) => state = state.copyWith(themeMode: mode);
  void setCurrency(String code) => state = state.copyWith(currencyCode: code);
  void setNumberStyle(NumberStyle style) => state = state.copyWith(numberStyle: style);
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

/// The formatter for the current currency and number style.
final moneyFormatterProvider = Provider<MoneyFormatter>((ref) {
  final s = ref.watch(appSettingsProvider);
  return MoneyFormatter(style: s.numberStyle, currencyCode: s.currencyCode);
});
