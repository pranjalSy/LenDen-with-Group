import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/contacts/ui/contacts_screen.dart';
import '../../features/groups/ui/groups_screen.dart';
import '../../features/home/ui/home_screen.dart';
import '../../features/lenden/ui/entry_form_screen.dart';
import '../../features/settings/ui/settings_screen.dart';
import 'app_shell.dart';

final GlobalKey<NavigatorState> _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Routes. Phase 2 adds /onboarding/* and /lock with the global redirect
/// (onboarding not done → /onboarding/welcome; locked → /lock).
GoRouter buildRouter() => GoRouter(
      navigatorKey: _rootKey,
      initialLocation: '/home',
      routes: <RouteBase>[
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(shell: shell),
          branches: <StatefulShellBranch>[
            StatefulShellBranch(routes: <RouteBase>[
              GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
            ]),
            StatefulShellBranch(routes: <RouteBase>[
              GoRoute(path: '/contacts', builder: (context, state) => const ContactsScreen()),
            ]),
            StatefulShellBranch(routes: <RouteBase>[
              GoRoute(path: '/groups', builder: (context, state) => const GroupsScreen()),
            ]),
            StatefulShellBranch(routes: <RouteBase>[
              GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
            ]),
          ],
        ),
        GoRoute(
          parentNavigatorKey: _rootKey,
          path: '/entry/new',
          pageBuilder: (context, state) {
            final kind = EntryKind.values.asNameMap()[state.uri.queryParameters['kind']] ?? EntryKind.gave;
            return MaterialPage<void>(fullscreenDialog: true, child: EntryFormScreen(kind: kind));
          },
        ),
      ],
    );
