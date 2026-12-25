import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/domain/auth_state.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/session_loading_screen.dart';
import '../../features/dashboard/presentation/admin_dashboard_screen.dart';
import '../../features/dashboard/presentation/baker_dashboard_screen.dart';
import '../../features/dashboard/presentation/bakery_cashier_dashboard_screen.dart';
import '../../features/dashboard/presentation/drinks_cashier_dashboard_screen.dart';
import '../../features/dashboard/presentation/waiter_dashboard_screen.dart';
import '../../features/employees/presentation/employee_management_screen.dart';
import '../../features/inventory/presentation/finished_stock_screen.dart';
import '../../features/inventory/presentation/ingredient_management_screen.dart';
import '../../features/inventory/presentation/inventory_categories_screen.dart';
import '../../features/inventory/presentation/inventory_dashboard_screen.dart';
import '../../features/inventory/presentation/inventory_movements_screen.dart';
import '../../features/inventory/presentation/inventory_receiving_screen.dart';
import '../../features/inventory/presentation/inventory_valuation_screen.dart';
import '../../features/inventory/presentation/low_stock_alerts_screen.dart';
import '../../features/ledger/presentation/admin_waiter_account_detail_screen.dart';
import '../../features/ledger/presentation/admin_waiter_accounts_screen.dart';
import '../../features/ledger/presentation/waiter_account_screen.dart';
import '../../features/menu/presentation/category_management_screen.dart';
import '../../features/menu/presentation/menu_management_screen.dart';
import '../../features/menu/presentation/product_editor_screen.dart';
import '../../features/menu/presentation/role_menu_screen.dart';
import '../../features/orders/domain/order_models.dart';
import '../../features/orders/presentation/create_order_screen.dart';
import '../../features/orders/presentation/order_detail_screen.dart';
import '../../features/orders/presentation/waiter_orders_screen.dart';
import '../../features/production/presentation/baker_production_screen.dart';
import '../../features/production/presentation/production_history_screen.dart';
import '../../features/recipes/presentation/recipe_management_screen.dart';
import '../../features/reports/domain/report_models.dart';
import '../../features/reports/presentation/report_detail_screen.dart';
import '../../features/reports/presentation/reports_hub_screen.dart';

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
          GoRoute(
            path: 'reports',
            name: 'admin-reports',
            builder: (context, state) => const ReportsHubScreen(),
            routes: [
              GoRoute(
                path: ':report',
                name: 'admin-report-detail',
                builder: (context, state) {
                  final report = ReportKey.fromWire(
                    state.pathParameters['report'],
                  );
                  if (report == null) {
                    return const ReportsHubScreen();
                  }
                  return ReportDetailScreen(report: report);
                },
              ),
            ],
          ),
          GoRoute(
            path: 'waiter-accounts',
            name: 'admin-waiter-accounts',
            builder: (context, state) => const AdminWaiterAccountsScreen(),
            routes: [
              GoRoute(
                path: ':waiterId',
                name: 'admin-waiter-account-detail',
                builder: (context, state) => AdminWaiterAccountDetailScreen(
                  waiterId: state.pathParameters['waiterId'] ?? '',
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'inventory',
            name: 'admin-inventory',
            builder: (context, state) => const InventoryDashboardScreen(),
            routes: [
              GoRoute(
                path: 'categories',
                name: 'admin-inventory-categories',
                builder: (context, state) =>
                    const InventoryCategoriesScreen(),
              ),
              GoRoute(
                path: 'receiving',
                name: 'admin-inventory-receiving',
                builder: (context, state) =>
                    const InventoryReceivingScreen(),
              ),
              GoRoute(
                path: 'movements',
                name: 'admin-inventory-movements',
                builder: (context, state) =>
                    const InventoryMovementsScreen(),
              ),
              GoRoute(
                path: 'valuation',
                name: 'admin-inventory-valuation',
                builder: (context, state) =>
                    const InventoryValuationScreen(),
              ),
              GoRoute(
                path: 'low-stock',
                name: 'admin-inventory-low-stock',
                builder: (context, state) =>
                    const LowStockAlertsScreen(role: AppRole.admin),
              ),
            ],
          ),
          GoRoute(
            path: 'ingredients',
            name: 'admin-ingredients',
            builder: (context, state) =>
                const IngredientManagementScreen(role: AppRole.admin),
          ),
          GoRoute(
            path: 'recipes',
            name: 'admin-recipes',
            builder: (context, state) => const RecipeManagementScreen(),
          ),
          GoRoute(
            path: 'bakery-stock',
            name: 'admin-bakery-stock',
            builder: (context, state) =>
                const FinishedStockScreen(role: AppRole.admin),
          ),
          GoRoute(
            path: 'menu',
            name: 'admin-menu',
            builder: (context, state) => const MenuManagementScreen(),
            routes: [
              GoRoute(
                path: 'categories',
                name: 'admin-menu-categories',
                builder: (context, state) => const CategoryManagementScreen(),
              ),
              GoRoute(
                path: 'new',
                name: 'admin-menu-new',
                builder: (context, state) => const ProductEditorScreen(),
              ),
              GoRoute(
                path: ':id',
                name: 'admin-menu-product',
                builder: (context, state) =>
                    ProductEditorScreen(productId: state.pathParameters['id']),
              ),
              GoRoute(
                path: ':id/edit',
                name: 'admin-menu-product-edit',
                builder: (context, state) =>
                    ProductEditorScreen(productId: state.pathParameters['id']),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/baker',
        name: 'baker-dashboard',
        builder: (context, state) => const BakerDashboardScreen(),
        routes: [
          GoRoute(
            path: 'production',
            name: 'baker-production',
            builder: (context, state) => const BakerProductionScreen(),
            routes: [
              GoRoute(
                path: 'history',
                name: 'baker-production-history',
                builder: (context, state) => const ProductionHistoryScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'ingredients',
            name: 'baker-ingredients',
            builder: (context, state) =>
                const IngredientManagementScreen(role: AppRole.baker),
          ),
          GoRoute(
            path: 'low-stock',
            name: 'baker-low-stock',
            builder: (context, state) =>
                const LowStockAlertsScreen(role: AppRole.baker),
          ),
          GoRoute(
            path: 'menu',
            name: 'baker-menu',
            builder: (context, state) =>
                const RoleMenuScreen(role: AppRole.baker),
          ),
        ],
      ),
      GoRoute(
        path: '/bakery-cashier',
        name: 'bakery-cashier-dashboard',
        builder: (context, state) => const BakeryCashierDashboardScreen(),
        routes: [
          GoRoute(
            path: 'low-stock',
            name: 'bakery-cashier-low-stock',
            builder: (context, state) =>
                const LowStockAlertsScreen(role: AppRole.bakeryCashier),
          ),
          GoRoute(
            path: 'menu',
            name: 'bakery-cashier-menu',
            builder: (context, state) =>
                const RoleMenuScreen(role: AppRole.bakeryCashier),
          ),
        ],
      ),
      GoRoute(
        path: '/drinks-cashier',
        name: 'drinks-cashier-dashboard',
        builder: (context, state) => const DrinksCashierDashboardScreen(),
        routes: [
          GoRoute(
            path: 'low-stock',
            name: 'drinks-cashier-low-stock',
            builder: (context, state) =>
                const LowStockAlertsScreen(role: AppRole.drinksCashier),
          ),
          GoRoute(
            path: 'menu',
            name: 'drinks-cashier-menu',
            builder: (context, state) =>
                const RoleMenuScreen(role: AppRole.drinksCashier),
          ),
        ],
      ),
      GoRoute(
        path: '/waiter',
        name: 'waiter-dashboard',
        builder: (context, state) => const WaiterDashboardScreen(),
        routes: [
          GoRoute(
            path: 'orders',
            name: 'waiter-orders',
            builder: (context, state) => WaiterOrdersScreen(
              initialView: state.uri.queryParameters['view'] == 'history'
                  ? OrderListView.history
                  : OrderListView.active,
            ),
            routes: [
              GoRoute(
                path: 'new',
                name: 'waiter-order-new',
                builder: (context, state) => const CreateOrderScreen(),
              ),
              GoRoute(
                path: ':id',
                name: 'waiter-order-detail',
                builder: (context, state) => OrderDetailScreen(
                  orderId: state.pathParameters['id'] ?? '',
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'account',
            name: 'waiter-account',
            builder: (context, state) => const WaiterAccountScreen(),
          ),
          GoRoute(
            path: 'menu',
            name: 'waiter-menu',
            builder: (context, state) =>
                const RoleMenuScreen(role: AppRole.waiter),
          ),
        ],
      ),
    ],
  );
});
