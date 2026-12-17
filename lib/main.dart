import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'core/di/injection_container.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'domain/repositories/admin_user_repository.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/repositories/category_repository.dart';
import 'domain/repositories/collection_repository.dart';
import 'domain/repositories/product_repository.dart';
import 'logic/admin_user/admin_user_event.dart';
import 'logic/admin_user/customer_bloc.dart';
import 'logic/admin_user/seller_bloc.dart';
import 'logic/auth/auth_bloc.dart';
import 'logic/auth/auth_event.dart';
import 'logic/auth/auth_state.dart';
import 'logic/category/category_bloc.dart';
import 'logic/category/category_event.dart';
import 'logic/collection/collection_bloc.dart';
import 'logic/collection/collection_event.dart';
import 'logic/order/order_bloc.dart';
import 'logic/access/access_management_bloc.dart';
import 'data/services/access_management_api_service.dart';
import 'logic/order/order_event.dart';
import 'logic/product/product_bloc.dart';
import 'logic/product/product_event.dart';
import 'logic/theme/theme_bloc.dart';
import 'logic/theme/theme_state.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await InjectionContainer.instance.init();
  runApp(const SellerHubApp());
}

class SellerHubApp extends StatelessWidget {
  final AuthRepository? authRepository;
  final ProductRepository? productRepository;
  final CollectionRepository? collectionRepository;
  final CategoryRepository? categoryRepository;
  final AdminUserRepository? adminUserRepository;

  const SellerHubApp({
    super.key,
    this.authRepository,
    this.productRepository,
    this.collectionRepository,
    this.categoryRepository,
    this.adminUserRepository,
  });

  @override
  Widget build(BuildContext context) {
    final authRepo = authRepository ?? InjectionContainer.instance.authRepository;
    final productRepo = productRepository ?? InjectionContainer.instance.productRepository;
    final collectionRepo = collectionRepository ?? InjectionContainer.instance.collectionRepository;
    final categoryRepo = categoryRepository ?? InjectionContainer.instance.categoryRepository;
    final adminUserRepo = adminUserRepository ?? InjectionContainer.instance.adminUserRepository;

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: authRepo),
        RepositoryProvider<ProductRepository>.value(value: productRepo),
        RepositoryProvider<CollectionRepository>.value(value: collectionRepo),
        RepositoryProvider<CategoryRepository>.value(value: categoryRepo),
        RepositoryProvider<AdminUserRepository>.value(value: adminUserRepo),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<ThemeBloc>(create: (_) => ThemeBloc()),
          BlocProvider<AuthBloc>(
            create: (ctx) => AuthBloc(
              authRepository: ctx.read<AuthRepository>(),
            )..add(CheckAuthStatus()),
          ),
          BlocProvider<ProductBloc>(
            create: (ctx) => ProductBloc(
              productRepository: ctx.read<ProductRepository>(),
            ),
          ),
          BlocProvider<CollectionBloc>(
            create: (ctx) => CollectionBloc(
              collectionRepository: ctx.read<CollectionRepository>(),
            ),
          ),
          BlocProvider<CategoryBloc>(
            create: (ctx) => CategoryBloc(
              categoryRepository: ctx.read<CategoryRepository>(),
            ),
          ),
          BlocProvider<SellerBloc>(
            create: (ctx) => SellerBloc(
              repository: ctx.read<AdminUserRepository>(),
            ),
          ),
          BlocProvider<CustomerBloc>(
            create: (ctx) => CustomerBloc(
              repository: ctx.read<AdminUserRepository>(),
            ),
          ),
          BlocProvider<OrderBloc>(
            create: (_) => OrderBloc(
              apiClient: InjectionContainer.instance.apiClient,
            ),
          ),
          BlocProvider<AccessManagementBloc>(
            create: (_) => AccessManagementBloc(
              api: AccessManagementApiService(apiClient: InjectionContainer.instance.apiClient),
            ),
          ),
        ],
        child: BlocListener<AuthBloc, AuthState>(
          listenWhen: (prev, curr) => prev.status != curr.status,
          listener: (context, authState) {
            if (authState.status == AuthStatus.authenticated) {
              final session = authState.session;
              context.read<ProductBloc>().add(const InitializeProducts(page: 0, size: 20));
              context.read<CollectionBloc>().add(const InitializeCollections());
              context.read<CategoryBloc>().add(const InitializeCategories());
              context.read<SellerBloc>().add(const InitializeAdminUsers());
              if (session != null &&
                  (session.isAdmin || session.hasAnyPermission(['ACCESS_VIEW', 'ACCESS_MANAGE']))) {
                context.read<AccessManagementBloc>().add(const LoadAccessManagement());
              }
              context.read<CustomerBloc>().add(const InitializeAdminUsers());
              context.read<OrderBloc>().add(const LoadAdminOrders(page: 0, size: 50));
            } else if (authState.status == AuthStatus.unauthenticated) {
              context.read<OrderBloc>().add(const ResetAdminOrders());
              AppRouter.router.go('/login');
            }
          },
          child: BlocBuilder<ThemeBloc, ThemeState>(
            builder: (context, themeState) {
            return MaterialApp.router(
              title: '${themeState.brandName} — Enterprise Agri-Commerce',
              debugShowCheckedModeBanner: false,
              localizationsDelegates: const [
                FlutterQuillLocalizations.delegate,
              ],
              routerConfig: AppRouter.router,
              builder: (context, child) => SelectionArea(
                child: child ?? const SizedBox.shrink(),
              ),
              theme: AppTheme.createTheme(
                palette: themeState.currentPalette,
                isDark: false,
              ),
              darkTheme: AppTheme.createTheme(
                palette: themeState.currentPalette,
                isDark: true,
              ),
              themeMode: themeState.isDark ? ThemeMode.dark : ThemeMode.light,
              themeAnimationDuration: const Duration(milliseconds: 480),
              themeAnimationCurve: Curves.easeInOutCubic,
            );
          },
        ),
        ),
      ),
    );
  }
}
