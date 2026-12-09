import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/calendar/presentation/calendar_page.dart';
import '../../features/classroom/presentation/classroom_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/muse/presentation/muse_page.dart';
import '../../features/recurrences/presentation/recurrences_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/shifts/presentation/shifts_page.dart';
import '../../features/statistics/presentation/statistics_page.dart';
import '../../features/tasks/presentation/tasks_page.dart';
import '../shell/guide_shell.dart';
import 'guide_destinations.dart';

/// Guide の宣言的ルーター（go_router — ui-ux-pro-max Flutter 指針準拠）。
final guideRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: GuideDestination.home.path,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return GuideShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.home.path,
                name: GuideDestination.home.name,
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.calendar.path,
                name: GuideDestination.calendar.name,
                builder: (context, state) => const CalendarPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.tasks.path,
                name: GuideDestination.tasks.name,
                builder: (context, state) => const TasksPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.recurrences.path,
                name: GuideDestination.recurrences.name,
                builder: (context, state) => const RecurrencesPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.shifts.path,
                name: GuideDestination.shifts.name,
                builder: (context, state) => const ShiftsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.classroom.path,
                name: GuideDestination.classroom.name,
                builder: (context, state) => const ClassroomPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.muse.path,
                name: GuideDestination.muse.name,
                builder: (context, state) => const MusePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.statistics.path,
                name: GuideDestination.statistics.name,
                builder: (context, state) => const StatisticsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: GuideDestination.settings.path,
                name: GuideDestination.settings.name,
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
