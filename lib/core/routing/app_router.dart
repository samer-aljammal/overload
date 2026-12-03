import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/settings_repository.dart';
import '../../features/food/food_screen.dart';
import '../../features/history/session_report_screen.dart';
import '../../features/onboarding/welcome_screen.dart';
import '../../features/program/day_editor_screen.dart';
import '../../features/program/import_screen.dart';
import '../../features/program/program_screen.dart';
import '../../features/progress/exercise_progress_screen.dart';
import '../../features/progress/progress_screen.dart';
import '../../features/session/session_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/today/today_screen.dart';
import '../di/injector.dart';
import '../widgets/app_shell.dart';

GoRouter buildRouter() {
  final settings = sl<SettingsRepository>();
  return GoRouter(
    initialLocation: '/today',
    refreshListenable: settings,
    redirect: (context, state) {
      final atWelcome = state.matchedLocation == '/welcome';
      // Importing is reachable from the welcome screen before onboarding.
      if (state.matchedLocation == '/import') return null;
      if (!settings.onboarded && !atWelcome) return '/welcome';
      if (settings.onboarded && atWelcome) return '/today';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/import', builder: (_, _) => const ImportScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/today', builder: (_, _) => const TodayScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/food', builder: (_, _) => const FoodScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/progress',
                builder: (_, _) => const ProgressScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/program',
                builder: (_, _) => const ProgramScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/session/:id',
        pageBuilder: (_, state) => _slideUp(
          state,
          SessionScreen(sessionId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/report/:id',
        builder: (_, state) => SessionReportScreen(
          sessionId: state.pathParameters['id']!,
          justFinished: state.uri.queryParameters['done'] == '1',
        ),
      ),
      GoRoute(
        path: '/day/:id',
        builder: (_, state) =>
            DayEditorScreen(dayId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/exercise/:id',
        builder: (_, state) =>
            ExerciseProgressScreen(exerciseId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
    ],
  );
}

/// The session opens like a sheet from the bottom: it is a mode you enter
/// and leave, not a page in a stack.
CustomTransitionPage<void> _slideUp(GoRouterState state, Widget child) =>
    CustomTransitionPage(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: const Cubic(0.05, 0.7, 0.1, 1.0),
          reverseCurve: const Cubic(0.3, 0.0, 0.8, 0.15),
        );
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.12),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
