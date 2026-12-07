import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../logic/auth/auth_bloc.dart';
import '../../logic/auth/auth_state.dart';
import '../../presentation/auth/views/login_view.dart';
import '../../presentation/dashboard/views/dashboard_view.dart';
import 'route_names.dart';

class AppRouter {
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
        builder: (context, state) => const DashboardView(),
      ),
    ],
  );
}
