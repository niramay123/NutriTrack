import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/nt_shell.dart';
import '../features/authentication/login_screen.dart';
import '../features/authentication/splash_screen.dart';
import '../features/children/child_profile_screen.dart';
import '../features/children/child_registry_screen.dart';
import '../features/children/child_search_screen.dart';
import '../features/children/register_child_screen.dart';
import '../features/children/registration_review_screen.dart';
import '../features/children/registration_saved_screen.dart';
import '../features/dashboard/home_screen.dart';
import '../features/followups/followup_list_screen.dart';
import '../features/followups/next_child_screen.dart';
import '../features/followups/visited_awcs_summary_screen.dart';
import '../features/imports/duplicate_review_screen.dart';
import '../features/imports/import_workbook_screen.dart';
import '../features/locations/awc_selection_screen.dart';
import '../features/reports/centre_report_screen.dart';
import '../features/reports/report_filters_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/screening/comparison_screen.dart';
import '../features/screening/quick_screening_screen.dart';
import '../features/screening/screening_saved_screen.dart';
import '../features/settings/audit_trail_screen.dart';
import '../features/settings/profile_settings_screen.dart';
import '../features/sync/offline_sync_screen.dart';
import '../features/sync/online_synced_screen.dart';

/// Builds the complete GoRouter mapping all 22 Figma frames and 4 primary tabs.
GoRouter createNutriTrackRouter({
  String initialLocation = '/splash',
  bool autoAdvanceSplash = true,
}) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) =>
            SplashScreen(autoAdvance: autoAdvanceSplash),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            NtNavigationShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/children',
                builder: (context, state) => const ChildRegistryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/follow-ups',
                builder: (context, state) => const FollowUpListScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
      // Secondary pushed routes covering the remaining Figma frames
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/awc-selection',
        builder: (context, state) => const AwcSelectionScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/children/search',
        builder: (context, state) => const ChildSearchScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/children/register',
        builder: (context, state) => const RegisterChildScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/children/register/review',
        builder: (context, state) => const RegistrationReviewScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/children/register/saved',
        builder: (context, state) => const RegistrationSavedScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/children/:childId',
        builder: (context, state) => ChildProfileScreen(
          childId: state.pathParameters['childId'] ?? 'child-0264',
        ),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/screening/:childId',
        builder: (context, state) => QuickScreeningScreen(
          childId: state.pathParameters['childId'] ?? 'child-0264',
          editScreeningId: state.uri.queryParameters['edit'],
          initialVisitParam: state.uri.queryParameters['visit'],
        ),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/screening/:childId/more-details',
        builder: (context, state) => QuickScreeningScreen(
          childId: state.pathParameters['childId'] ?? 'child-0264',
          initiallyExpandedMoreDetails: true,
        ),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/screening/:childId/comparison',
        builder: (context, state) => ComparisonScreen(
          childId: state.pathParameters['childId'] ?? 'child-0264',
        ),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/screening/:childId/saved',
        builder: (context, state) => ScreeningSavedScreen(
          childId: state.pathParameters['childId'] ?? 'child-0264',
        ),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/follow-ups/next-child',
        builder: (context, state) => const NextChildScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/follow-ups/visited-summary',
        builder: (context, state) => const VisitedAwcsSummaryScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/reports/filters',
        builder: (context, state) => const ReportFiltersScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/reports/centre',
        builder: (context, state) => const CentreReportScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/settings',
        builder: (context, state) => const ProfileSettingsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/sync',
        builder: (context, state) => const OfflineSyncScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/sync/online',
        builder: (context, state) => const OnlineSyncedScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/imports',
        builder: (context, state) => const ImportWorkbookScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/duplicates',
        builder: (context, state) => const DuplicateReviewScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: '/admin/audit',
        builder: (context, state) => const AuditTrailScreen(),
      ),
    ],
  );
}
