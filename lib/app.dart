import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';

class LenDenApp extends ConsumerStatefulWidget {
  const LenDenApp({super.key});

  @override
  ConsumerState<LenDenApp> createState() => _LenDenAppState();
}

class _LenDenAppState extends ConsumerState<LenDenApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appSettingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      title: 'LenDen',
      debugShowCheckedModeBanner: false,
      theme: buildLdTheme(Brightness.light),
      darkTheme: buildLdTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: _router,
    );
  }
}
