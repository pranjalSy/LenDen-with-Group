import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ld_tokens.dart';

export 'ld_tokens.dart';

/// Builds the Material theme from the LenDen tokens ("Obsidian Jade").
/// Light is calm off-white; dark is OLED black with neutral, untinted greys.
ThemeData buildLdTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? LdColors.light : LdColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.brand,
    onPrimary: c.onBrand,
    secondary: c.brand,
    onSecondary: c.onBrand,
    error: c.danger,
    onError: c.onBrand,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.textSecondary,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface2,
    surfaceContainerHigh: c.surface3,
    surfaceContainerHighest: c.surface3,
    outline: c.borderControl,
    outlineVariant: c.hairline,
    scrim: c.scrim,
  );

  TextStyle s(TextStyle t, Color color) => t.copyWith(color: color);
  final text = TextTheme(
    displayLarge: s(LdType.hero, c.text),
    headlineLarge: s(LdType.title, c.text),
    headlineMedium: s(LdType.figure, c.text),
    titleLarge: s(LdType.headline, c.text),
    titleMedium: s(LdType.rowTitle, c.text),
    titleSmall: s(LdType.label, c.text),
    bodyLarge: s(LdType.body, c.text),
    bodyMedium: s(LdType.body, c.text),
    bodySmall: s(LdType.caption, c.textSecondary),
    labelLarge: s(LdType.label, c.text),
    labelMedium: s(LdType.micro, c.textSecondary),
    labelSmall: s(LdType.micro, c.textSecondary),
  );

  final overlay = brightness == Brightness.light
      ? SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent)
      : SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    fontFamily: LdType.sans,
    fontFamilyFallback: LdType.fallback,
    textTheme: text,
    extensions: <ThemeExtension<dynamic>>[c],
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: overlay,
      titleTextStyle: s(LdType.headline, c.text),
    ),
    // What sits higher is lighter in dark: bg < surface (cards) < sheet.
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.sheet, modalBackgroundColor: c.sheet),
    dialogTheme: DialogThemeData(backgroundColor: c.sheet),
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.text, size: 24),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.brand,
        foregroundColor: c.onBrand,
        minimumSize: const Size.fromHeight(Ld.sizeControl),
        shape: const StadiumBorder(),
        textStyle: LdType.label,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.snack,
      contentTextStyle: LdType.body.copyWith(color: c.onSnack, fontWeight: FontWeight.w500),
      actionTextColor: c.snackAction,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ld.radiusCard)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        // iOS style: from the right over a page that drifts left, back with a
        // swipe from the edge, full-screen forms from the bottom. Only moves
        // pages, no fades, so it is light too.
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

extension LdThemeContext on BuildContext {
  /// The LenDen colour tokens for the current theme.
  LdColors get ld => Theme.of(this).extension<LdColors>()!;
}
