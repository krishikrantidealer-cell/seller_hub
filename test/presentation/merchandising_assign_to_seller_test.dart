import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/domain/repositories/product_repository.dart';
import 'package:seller_hub/logic/admin_user/seller_bloc.dart';
import 'package:seller_hub/logic/product/product_bloc.dart';
import 'package:seller_hub/presentation/dashboard/views/merchandising_studio_view.dart';
import 'package:seller_hub/presentation/dashboard/widgets/assign_products_to_seller_pane.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _surface(String key, String group, String title) =>
    {'surfaceKey': key, 'surfaceType': 'CUSTOM', 'groupLabel': group, 'title': title};

void main() {
  final requests = <String>[];
  Completer<void>? holdSave;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'auth_access_token': 'x.eyJleHAiOjQxMDI0NDQ4MDB9.x'});
    await InjectionContainer.instance.init(
      httpClient: MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.method == 'PATCH') await holdSave?.future;
        final Object data;
        if (request.url.path.endsWith('/surfaces/detail')) {
          data = {
            'placements': [
              {'productId': 'p1', 'title': 'Sample product A'},
            ],
          };
        } else if (request.url.path.endsWith('/surfaces')) {
          data = [
            _surface('home:new', 'Homepage Sections', 'New Arrivals'),
            _surface('brand:1', 'Brands', 'Sample Brand'),
          ];
        } else {
          data = {'id': 'p1', 'title': 'Sample product A', 'sellerId': 's1', 'sellerName': 'Shop One'};
        }
        return http.Response(jsonEncode({'success': true, 'data': data}), 200,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  setUp(() {
    requests.clear();
    holdSave = null;
  });

  Future<void> open(WidgetTester tester, {bool isWide = true}) async {
    tester.view
      ..physicalSize = Size(isWide ? 2400 : 1400, 1200) // The test font is far wider than the real one.
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = InjectionContainer.instance;
    final products = ProductBloc(productRepository: container.productRepository);
    final sellers = SellerBloc(repository: container.adminUserRepository);
    addTearDown(products.close);
    addTearDown(sellers.close);
    products.emit(products.state.copyWith(allCatalogProducts: [
      Product.fromJson(const {'id': 'p1', 'title': 'Sample product A'}),
      Product.fromJson(const {'id': 'p2', 'title': 'Sample product B', 'sellerId': 's1', 'sellerName': 'Shop One'}),
    ]));
    sellers.emit(sellers.state.copyWith(users: [
      AdminUser.fromJson(const {'id': 's1', 'shopName': 'Shop One', 'role': 'ROLE_SELLER'}),
      AdminUser.fromJson(const {'id': 's2', 'shopName': 'Shop Two', 'role': 'ROLE_SELLER'}),
      AdminUser.fromJson(const {'id': 's3', 'shopName': 'Blocked Shop', 'role': 'ROLE_SELLER', 'isBlocked': true}),
    ]));
    await tester.pumpWidget(RepositoryProvider<ProductRepository>.value(
      value: container.productRepository,
      child: MultiBlocProvider(
        providers: [
          BlocProvider<ProductBloc>.value(value: products),
          BlocProvider<SellerBloc>.value(value: sellers),
        ],
        child: MaterialApp(home: Scaffold(body: MerchandisingStudioView(isWide: isWide))),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openGroup(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('every section starts closed, and searching opens the matches', (tester) async {
    await open(tester);
    expect(find.text('Homepage Sections (1)'), findsOneWidget);
    expect(find.text('Sample Brand'), findsNothing);
    expect(find.text('Shop One'), findsNothing);

    await openGroup(tester, 'Brands (1)');
    expect(find.text('Sample Brand'), findsOneWidget);
    expect(find.text('Shop One'), findsNothing);

    final search = find.byType(TextField).first;
    await tester.enterText(search, 'shop one');
    await tester.pumpAndSettle();
    expect(find.text('Shop One'), findsOneWidget);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(find.text('Shop One'), findsNothing);
  });

  testWidgets('sellers are listed below Brands and open without ordering controls', (tester) async {
    await open(tester);
    final group = find.text('Assign to Seller (2)');
    expect(group, findsOneWidget);
    expect(find.text('Assign to Seller'), findsNothing);
    expect(find.text('Blocked Shop'), findsNothing);
    expect(tester.getTopLeft(group).dy, greaterThan(tester.getTopLeft(find.text('Brands (1)')).dy));
    expect(find.byType(ReorderableListView), findsOneWidget);

    await openGroup(tester, 'Homepage Sections (1)');
    await openGroup(tester, 'Assign to Seller (2)');
    await tester.tap(find.text('Shop One'));
    await tester.pumpAndSettle();
    expect(find.byType(AssignProductsToSellerPane), findsOneWidget);
    expect(find.text('Sample product B'), findsOneWidget);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.text('Publish Live'), findsNothing);

    requests.clear();
    await tester.tap(find.text('New Arrivals'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(requests, isEmpty, reason: 'reloading would drop unsaved changes');
  });

  testWidgets('cannot leave the seller while products are being saved', (tester) async {
    await open(tester);
    await openGroup(tester, 'Assign to Seller (2)');
    await tester.tap(find.text('Shop One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No seller yet (1)'));
    await tester.pump();
    await tester.tap(find.text('Sample product A'));
    await tester.pump();
    await tester.tap(find.text('Assign 1 product'));
    await tester.pumpAndSettle();
    holdSave = Completer<void>();
    await tester.tap(find.text('Yes, assign'));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Shop Two'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('still being assigned'), findsOneWidget);
    expect(find.textContaining('Assigning 0 of 1'), findsOneWidget);

    holdSave!.complete();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 5));
    expect(requests.where((r) => r.startsWith('PATCH')).length, 1);
    await tester.tap(find.text('Shop Two'));
    await tester.pump();
    expect(find.text('This seller has no products yet.'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('small screens pick a seller from the location dropdown', (tester) async {
    await open(tester, isWide: false);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assign to Seller: Shop One').last);
    await tester.pumpAndSettle();

    expect(find.byType(AssignProductsToSellerPane), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });
}
