import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/login_screen.dart';
import 'features/auth/privacy_screen.dart';
import 'features/auth/register_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/auth/welcome_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/doses/dose_confirmation_screen.dart';
import 'features/history/history_screen.dart';
import 'features/medications/medication_detail_screen.dart';
import 'features/medications/medication_form_screen.dart';
import 'features/medications/medications_screen.dart';
import 'features/members/member_detail_screen.dart';
import 'features/members/member_form_screen.dart';
import 'features/members/members_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/schedule/daily_schedule_screen.dart';
import 'features/schedule/schedule_config_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/stock/stock_screen.dart';
import 'state/auth_controller.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

const _publicRoutes = {'/welcome', '/login', '/register', '/privacy'};

int? _intParam(GoRouterState s, String name) => int.tryParse(s.uri.queryParameters[name] ?? '');

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen(authControllerProvider, (_, next) => auth.value = next);
  ref.onDispose(auth.dispose);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final status = auth.value.status;
      if (status == AuthStatus.unknown) return loc == '/splash' ? null : '/splash';
      if (status == AuthStatus.unauthenticated) {
        return _publicRoutes.contains(loc) ? null : '/welcome';
      }
      if (loc == '/splash' || loc == '/welcome' || loc == '/login' || loc == '/register') {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/privacy', builder: (_, _) => const PrivacyScreen()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(
        path: '/dose',
        builder: (_, s) => DoseConfirmationScreen(
          medicationId: _intParam(s, 'm') ?? 0,
          scheduledAt: DateTime.tryParse(s.uri.queryParameters['s'] ?? '') ?? DateTime.now(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => const DashboardScreen(),
              routes: [
                GoRoute(
                  path: 'schedule',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, _) => const DailyScheduleScreen(),
                ),
                GoRoute(
                  path: 'history',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, s) => HistoryScreen(medicationId: _intParam(s, 'med')),
                ),
                GoRoute(
                  path: 'stock',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, s) => StockScreen(focusMedicationId: _intParam(s, 'med')),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/medications',
              builder: (_, _) => const MedicationsScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, s) => MedicationFormScreen(initialMemberId: _intParam(s, 'member')),
                ),
                GoRoute(
                  path: ':id',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, s) =>
                      MedicationDetailScreen(medicationId: int.parse(s.pathParameters['id']!)),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, s) =>
                          MedicationFormScreen(medicationId: int.parse(s.pathParameters['id']!)),
                    ),
                    GoRoute(
                      path: 'schedule',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, s) =>
                          ScheduleConfigScreen(medicationId: int.parse(s.pathParameters['id']!)),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/members',
              builder: (_, _) => const MembersScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, _) => const MemberFormScreen(),
                ),
                GoRoute(
                  path: ':id',
                  parentNavigatorKey: rootNavigatorKey,
                  builder: (_, s) =>
                      MemberDetailScreen(memberId: int.parse(s.pathParameters['id']!)),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, s) =>
                          MemberFormScreen(memberId: int.parse(s.pathParameters['id']!)),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/reports',
              builder: (_, s) => ReportsScreen(initialMemberId: _intParam(s, 'member')),
            ),
          ]),
        ],
      ),
    ],
  );
});
