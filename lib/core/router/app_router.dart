import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/contacts/ui/contacts_screen.dart';
import '../../features/contacts/ui/ledger_screen.dart';
import '../../features/groups/ui/group_detail_screen.dart';
import '../../features/groups/ui/group_edit_screen.dart';
import '../../features/groups/ui/groups_screen.dart';
import '../../features/home/ui/home_screen.dart';
import '../../features/import_export/data/backup_csv.dart';
import '../../features/import_export/ui/import_screen.dart';
import '../../features/lenden/data/lenden_repository.dart';
import '../../features/lenden/ui/entry_form_screen.dart';
import '../../features/lenden/ui/lenden_form_screen.dart';
import '../../features/lock/ui/forgot_pin_screens.dart';
import '../../features/lock/ui/lock_screen.dart';
import '../../features/onboarding/ui/onboarding_screens.dart';
import '../../features/settings/ui/privacy_screen.dart';
import '../../features/settings/ui/security_screens.dart';
import '../../features/settings/ui/settings_screen.dart';
import '../../features/split/ui/bill_detail_screen.dart';
import '../../features/split/ui/group_form_screen.dart';
import 'app_shell.dart';
import 'root_pages.dart';
import 'tab_stack.dart';

/// What the redirect needs to know, read fresh on every navigation.
class RouteGuardState {
  const RouteGuardState({required this.onboardingDone, required this.locked, required this.pinResetAllowed});

  final bool onboardingDone;
  final bool locked;
  final bool pinResetAllowed;
}

/// The global redirect (TRD "Routing"):
/// onboarding not done → /onboarding/welcome; locked → /lock (Forgot PIN
/// allowed); unlocked → never back on onboarding or lock screens.
String? guard(RouteGuardState s, String path) {
  final inOnboarding = path.startsWith('/onboarding');
  final inLock = path.startsWith('/lock');
  if (!s.onboardingDone) return inOnboarding ? null : '/onboarding/welcome';
  if (s.locked) {
    if (path == '/lock/forgot/new-pin' && !s.pinResetAllowed) return '/lock/forgot';
    return inLock ? null : '/lock';
  }
  if (inOnboarding || inLock) return '/home';
  return null;
}

GoRouter buildRouter({required RouteGuardState Function() state, required Listenable refresh}) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, st) => guard(state(), st.uri.path),
    routes: <RouteBase>[
      GoRoute(path: '/onboarding/welcome', builder: (context, st) => const WelcomeScreen()),
      GoRoute(path: '/onboarding/privacy', builder: (context, st) => const PrivacyScreen()),
      GoRoute(path: '/onboarding/name', builder: (context, st) => const NameScreen()),
      GoRoute(path: '/onboarding/pin', builder: (context, st) => const CreatePinScreen()),
      GoRoute(path: '/onboarding/question', builder: (context, st) => const QuestionScreen()),
      GoRoute(path: '/onboarding/biometric', builder: (context, st) => const BiometricScreen()),
      GoRoute(
        path: '/lock',
        pageBuilder: (context, st) =>
            RootPage(key: st.pageKey, name: st.path, zoomIn: false, child: const LockScreen()),
      ),
      GoRoute(path: '/lock/forgot', builder: (context, st) => const ForgotPinScreen()),
      GoRoute(path: '/lock/forgot/answer', builder: (context, st) => const ForgotAnswerScreen()),
      GoRoute(path: '/lock/forgot/new-pin', builder: (context, st) => const ResetPinScreen()),
      GoRoute(path: '/lock/forgot/reset', builder: (context, st) => const ResetAppScreen()),
      StatefulShellRoute(
        // The other tabs are built behind Home, one after the other.
        navigatorContainerBuilder: (context, shell, children) => TabStack(
          index: shell.currentIndex,
          prepare: const <int, Duration>{1: Duration(milliseconds: 2800), 2: Duration(milliseconds: 4200), 3: Duration(milliseconds: 5000)},
          children: children,
        ),
        pageBuilder: (context, st, shell) => RootPage(
          key: st.pageKey,
          name: st.name,
          zoomIn: true,
          child: AppShell(shell: shell),
        ),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[GoRoute(path: '/home', builder: (context, st) => const HomeScreen())],
          ),
          StatefulShellBranch(
            preload: true,
            routes: <RouteBase>[GoRoute(path: '/contacts', builder: (context, st) => const ContactsScreen())],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[GoRoute(path: '/groups', builder: (context, st) => const GroupsScreen())],
          ),
          StatefulShellBranch(
            preload: true,
            routes: <RouteBase>[GoRoute(path: '/settings', builder: (context, st) => const SettingsScreen())],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/contacts/:personId',
        builder: (context, st) => LedgerScreen(personId: st.pathParameters['personId']!),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/entry/new',
        pageBuilder: (context, st) {
          final q = st.uri.queryParameters;
          final kind = EntryKind.values.asNameMap()[q['kind']] ?? EntryKind.gave;
          final Widget child = kind == EntryKind.split
              ? GroupFormScreen(groupId: q['groupId'])
              : LendenFormScreen(
                  type: kind == EntryKind.took ? EntryType.took : EntryType.gave,
                  personId: q['personId'],
                  newName: q['name'],
                  newPhone: q['phone'],
                );
          return MaterialPage<void>(fullscreenDialog: true, child: child);
        },
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/bills/:id/edit',
        pageBuilder: (context, st) =>
            MaterialPage<void>(fullscreenDialog: true, child: GroupFormScreen(billId: st.pathParameters['id'])),
      ),
      GoRoute(parentNavigatorKey: rootKey, path: '/settings/pin', builder: (context, st) => const ChangePinScreen()),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/settings/question',
        builder: (context, st) => const ChangeQuestionScreen(),
      ),
      GoRoute(parentNavigatorKey: rootKey, path: '/settings/privacy', builder: (context, st) => const PrivacyScreen()),
      GoRoute(parentNavigatorKey: rootKey, path: '/settings/delete', builder: (context, st) => const DeleteAllScreen()),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/settings/import',
        redirect: (context, st) => st.extra is ParsedBackup ? null : '/settings',
        builder: (context, st) => ImportScreen(backup: st.extra! as ParsedBackup),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/groups/new',
        pageBuilder: (context, st) => const MaterialPage<void>(fullscreenDialog: true, child: GroupEditScreen()),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/groups/:id',
        builder: (context, st) => GroupDetailScreen(groupId: st.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/bills/:id',
        builder: (context, st) => BillDetailScreen(billId: st.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/groups/:id/edit',
        pageBuilder: (context, st) =>
            MaterialPage<void>(fullscreenDialog: true, child: GroupEditScreen(groupId: st.pathParameters['id'])),
      ),
      GoRoute(
        parentNavigatorKey: rootKey,
        path: '/entry/:id/edit',
        pageBuilder: (context, st) =>
            MaterialPage<void>(fullscreenDialog: true, child: LendenFormScreen(entryId: st.pathParameters['id'])),
      ),
    ],
  );
}
