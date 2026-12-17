import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../logic/auth/auth_bloc.dart';
import '../../logic/auth/auth_state.dart';
import '../../presentation/auth/views/login_view.dart';
import '../../presentation/dashboard/views/dashboard_view.dart';
import 'route_names.dart';

class AppRouter {
  static Page<void> _dashPage(
    int navIndex, {
    int catalogSubTab = 0,
    int marketingTab = 0,
    String? detailId,
  }) {
    return NoTransitionPage<void>(
      key: const ValueKey('seller_hub_dashboard_shell'),
      child: DashboardView(
        initialNavIndex: navIndex,
        initialCatalogSubTab: catalogSubTab,
        initialMarketingTab: marketingTab,
        detailId: detailId,
      ),
    );
  }

  static final GoRouter router = GoRouter(
    initialLocation: RouteNames.login,
    redirect: (context, state) {
      final authState = context.read<AuthBloc>().state;
      final isLogin = state.matchedLocation == RouteNames.login;
      if (authState.status != AuthStatus.authenticated && !isLogin) {
        return RouteNames.login;
      }
      if (authState.status == AuthStatus.authenticated && isLogin) {
        return RouteNames.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.login,
        name: 'login',
        builder: (context, state) => const LoginView(),
      ),
      GoRoute(
        path: RouteNames.dashboard,
        name: 'dashboard',
        pageBuilder: (context, state) => _dashPage(0),
      ),
      GoRoute(
        path: RouteNames.catalog,
        name: 'catalog',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 0),
      ),
      GoRoute(
        path: RouteNames.collections,
        name: 'collections',
        pageBuilder: (context, state) => _dashPage(2, catalogSubTab: 1),
      ),
      GoRoute(
        path: RouteNames.categories,
        name: 'categories',
        pageBuilder: (context, state) => _dashPage(3, catalogSubTab: 2),
      ),
      GoRoute(
        path: RouteNames.banners,
        name: 'banners',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 3),
      ),
      GoRoute(
        path: RouteNames.merchandising,
        name: 'merchandising',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 4),
      ),
      GoRoute(
        path: RouteNames.brands,
        name: 'brands',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 5),
      ),
      GoRoute(
        path: '${RouteNames.catalog}/add-product',
        name: 'catalog-add-product',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 0, detailId: 'new'),
      ),
      GoRoute(
        path: '${RouteNames.catalog}/product/:id',
        name: 'catalog-product-detail',
        pageBuilder: (context, state) => _dashPage(1, catalogSubTab: 0, detailId: state.pathParameters['id']),
      ),
      GoRoute(
        path: RouteNames.sellers,
        name: 'users',
        pageBuilder: (context, state) => _dashPage(4),
      ),
      GoRoute(
        path: '${RouteNames.sellers}/:id',
        name: 'user-detail',
        pageBuilder: (context, state) => _dashPage(4, detailId: state.pathParameters['id']),
      ),
      GoRoute(
        path: RouteNames.orders,
        name: 'orders',
        pageBuilder: (context, state) => _dashPage(5),
      ),
      GoRoute(
        path: '${RouteNames.orders}/:id',
        name: 'order-detail',
        pageBuilder: (context, state) => _dashPage(5, detailId: state.pathParameters['id']),
      ),
      GoRoute(
        path: RouteNames.customers,
        name: 'customers',
        pageBuilder: (context, state) => _dashPage(6),
      ),
      GoRoute(
        path: '${RouteNames.customers}/:id',
        name: 'customer-detail',
        pageBuilder: (context, state) => _dashPage(6, detailId: state.pathParameters['id']),
      ),
      GoRoute(
        path: RouteNames.accessControl,
        name: 'access-control',
        pageBuilder: (context, state) => _dashPage(7),
      ),
      GoRoute(
        path: RouteNames.partnerLeads,
        name: 'partner-leads',
        pageBuilder: (context, state) => _dashPage(8),
      ),
      GoRoute(
        path: RouteNames.bulkEnquiries,
        name: 'bulk-enquiries',
        pageBuilder: (context, state) => _dashPage(9),
      ),
      GoRoute(
        path: RouteNames.marketing,
        name: 'marketing',
        pageBuilder: (context, state) => _dashPage(10, marketingTab: 0),
      ),
      GoRoute(
        path: RouteNames.marketingOrders,
        name: 'marketing-orders',
        pageBuilder: (context, state) => _dashPage(10, marketingTab: 1),
      ),
      GoRoute(
        path: RouteNames.marketingCampaigns,
        name: 'marketing-campaigns',
        pageBuilder: (context, state) => _dashPage(10, marketingTab: 2),
      ),
      GoRoute(
        path: RouteNames.marketingReports,
        name: 'marketing-reports',
        pageBuilder: (context, state) => _dashPage(10, marketingTab: 3),
      ),
      GoRoute(
        path: RouteNames.marketingSync,
        name: 'marketing-sync',
        pageBuilder: (context, state) => _dashPage(10, marketingTab: 4),
      ),
    ],
  );
}
