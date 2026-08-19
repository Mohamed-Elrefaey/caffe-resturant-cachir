import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/database/tables.dart';
import '../features/auth/application/auth_provider.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/dashboard/presentation/home_dashboard.dart';
import '../features/employees/presentation/employees_screen.dart';
import '../features/expenses/presentation/expenses_screen.dart';
import '../features/kitchen/presentation/kitchen_screen.dart';
import '../features/menu_management/presentation/menu_management_screen.dart';
import '../features/orders/presentation/orders_screen.dart';
import '../features/orders/presentation/pos_screen.dart';
import '../features/reports/presentation/reports_screen.dart';
import '../features/reservations/presentation/reservations_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/tables/presentation/floor_plan_screen.dart';

class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Ref ref) {
    ref.listen(authProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _AuthRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loggedIn = auth.isLoggedIn && auth.hasOpenShift;
      final atLogin = state.matchedLocation == '/login';

      if (!loggedIn) return atLogin ? null : '/login';
      if (loggedIn && atLogin) return '/home';

      if (state.matchedLocation == '/reports' || state.matchedLocation == '/expenses') {
        final role = auth.employee!.role;
        if (role != EmployeeRole.admin && role != EmployeeRole.manager) {
          return '/home';
        }
      }
      if (state.matchedLocation == '/menu-management' ||
          state.matchedLocation == '/employees' ||
          state.matchedLocation == '/settings') {
        if (auth.employee!.role != EmployeeRole.admin) {
          return '/home';
        }
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(onLoggedIn: () {}),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) {
          final role = ref.read(authProvider).employee?.role;
          if (role == EmployeeRole.cashier) {
            return const FloorPlanScreen(isHome: true);
          }
          return const HomeDashboardScreen();
        },
      ),
      GoRoute(
        path: '/pos',
        builder: (context, state) => PosScreen(
          tableId: state.uri.queryParameters['tableId'],
          orderId: state.uri.queryParameters['orderId'],
        ),
      ),
      GoRoute(
        path: '/takeaway',
        builder: (context, state) => const PosScreen(),
      ),
      GoRoute(
        path: '/tables',
        builder: (context, state) => const FloorPlanScreen(),
      ),
      GoRoute(
        path: '/kitchen',
        builder: (context, state) => const KitchenScreen(),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const OrdersScreen(),
      ),
      GoRoute(
        path: '/reservations',
        builder: (context, state) => const ReservationsScreen(),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/expenses',
        builder: (context, state) => const ExpensesScreen(),
      ),
      GoRoute(
        path: '/menu-management',
        builder: (context, state) => const MenuManagementScreen(),
      ),
      GoRoute(
        path: '/employees',
        builder: (context, state) => const EmployeesScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
});
