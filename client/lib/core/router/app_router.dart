import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/domain/auth_state.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/session_loading_screen.dart';
import '../../features/dashboard/presentation/admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/baker_dashboard_screen.dart';
import '../../features/dashboard/presentation/bakery_cashier_dashboard_screen.dart';
import '../../features/dashboard/presentation/drinks_cashier_dashboard_screen.dart';
import '../../features/dashboard/presentation/waiter_dashboard_screen.dart';
import '../../features/employees/presentation/employee_management_screen.dart';

class RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Re-evaluates GoRouter redirects when authentication or role changes.
final routerRefreshProvider = Provider<RouterRefreshNotifier>((ref) {
  final notifier = RouterRefreshNotifier();

  ref.listen<AuthState>(authControllerProvider, (previous, next) {
    if (previous?.status != next.status ||
        previous?.profile?.role != next.profile?.role) {
      notifier.refresh();
    }
  });

  ref.onDispose(notifier.dispose);
  return notifier;
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ref.watch(routerRefreshProvider);

  return GoRouter(
    initialLocation: '/loading',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final location = state.uri.path;

      if (auth.status == AuthStatus.initializing) {
        return location == '/loading' ? null : '/loading';
      }

      if (auth.status == AuthStatus.authenticated) {
        final role = auth.profile?.role;
        if (role == null) {
          return '/login';
        }

        final target = role.dashboardPath;
        final isOnDashboard =
            location == target || location.startsWith('$target/');
        return isOnDashboard ? null : target;
      }

      return location == '/login' ? null : '/login';
    },
    routes: [
      GoRoute(
        path: '/loading',
        name: 'session-loading',
        builder: (context, state) => const SessionLoadingScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin-dashboard',
        builder: (context, state) => const AdminDashboardScreen(),
        routes: [
          GoRoute(
            path: 'employees',
            name: 'admin-employees',
            builder: (context, state) => const EmployeeManagementScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/baker',
        name: 'baker-dashboard',
        builder: (context, state) => const BakerDashboardScreen(),
      ),
      GoRoute(
        path: '/bakery-cashier',
        name: 'bakery-cashier-dashboard',
        builder: (context, state) => const BakeryCashierDashboardScreen(),
      ),
      GoRoute(
        path: '/drinks-cashier',
        name: 'drinks-cashier-dashboard',
        builder: (context, state) => const DrinksCashierDashboardScreen(),
      ),
      GoRoute(
        path: '/waiter',
        name: 'waiter-dashboard',
        builder: (context, state) => const WaiterDashboardScreen(),
      ),
    ],
  );
});
