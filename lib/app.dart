import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/security/security_providers.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'features/lock/logic/lock_logic.dart';
import 'features/online/offline_gate.dart';
import 'features/online/online_providers.dart';

class LenDenApp extends ConsumerStatefulWidget {
  const LenDenApp({super.key});

  @override
  ConsumerState<LenDenApp> createState() => _LenDenAppState();
}

class _LenDenAppState extends ConsumerState<LenDenApp> {
  final ValueNotifier<int> _refresh = ValueNotifier<int>(0);
  late final GoRouter _router;
  late final BackButtonDispatcher _back;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    void bump(Object? _, Object? _) => _refresh.value++;
    ref.listenManual(appSettingsProvider.select((s) => s.onboardingDone), bump);
    ref.listenManual(lockProvider, bump);
    ref.listenManual(pinResetGateProvider, bump);
    _router = buildRouter(
      refresh: _refresh,
      state: () => RouteGuardState(
        onboardingDone: ref.read(appSettingsProvider).onboardingDone,
        locked: ref.read(lockProvider),
        pinResetAllowed: ref.read(pinResetGateProvider),
      ),
    );
    _back = OfflineBackDispatcher(() => ref.read(offlineBlockProvider));
    _life = AppLifecycleListener(onStateChange: (s) => ref.read(lockProvider.notifier).onLifecycle(s));
  }

  @override
  void dispose() {
    _life.dispose();
    _router.dispose();
    _refresh.dispose();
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
      routerDelegate: _router.routerDelegate,
      routeInformationParser: _router.routeInformationParser,
      routeInformationProvider: _router.routeInformationProvider,
      backButtonDispatcher: _back,
      builder: (context, child) => OfflineGate(child: child!),
      // Always ask the app about back. Left to itself, Flutter tells Android
      // after a tab change that nothing here handles back (the tab's own
      // navigator has one page), and one press then closes the app before
      // AppShell can go to Home or ask first. When nobody handles a press,
      // Flutter closes the app itself, as before.
      onNavigationNotification: (_) {
        SystemNavigator.setFrameworkHandlesBack(true);
        return true;
      },
    );
  }
}
