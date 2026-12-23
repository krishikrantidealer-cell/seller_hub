import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/collection.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/logic/admin_user/admin_user_state.dart';
import 'package:seller_hub/logic/admin_user/seller_bloc.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';
import 'package:seller_hub/logic/auth/auth_state.dart';
import 'package:seller_hub/logic/category/category_bloc.dart';
import 'package:seller_hub/logic/category/category_state.dart';
import 'package:seller_hub/logic/collection/collection_bloc.dart';
import 'package:seller_hub/logic/collection/collection_state.dart';
import 'package:seller_hub/logic/product/product_bloc.dart';
import 'package:seller_hub/logic/product/product_state.dart';
import 'package:seller_hub/presentation/dashboard/views/product_details_view.dart';

class _Auth extends Cubit<AuthState> implements AuthBloc {
  _Auth() : super(const AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Products extends Cubit<ProductState> implements ProductBloc {
  _Products() : super(const ProductState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sellers extends Cubit<AdminUserState> implements SellerBloc {
  _Sellers(super.initialState);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Categories extends Cubit<CategoryState> implements CategoryBloc {
  _Categories() : super(const CategoryState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Collections extends Cubit<CollectionState> implements CollectionBloc {
  _Collections() : super(const CollectionState(data: CollectionsData()));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('picking a non-branded seller hides the brand field; a branded one keeps the brand', (tester) async {
    tester.view.physicalSize = const Size(1600, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(create: (_) => _Auth()),
        BlocProvider<ProductBloc>(create: (_) => _Products()),
        BlocProvider<SellerBloc>(
          create: (_) => _Sellers(const AdminUserState(
            status: AdminUserStatus.loaded,
            users: [
              AdminUser(id: 's1', shopName: 'Shop One', phoneNumber: '9000000001', role: 'ROLE_SELLER'),
              AdminUser(
                id: 's2',
                shopName: 'Shop Two',
                phoneNumber: '9000000002',
                role: 'ROLE_SELLER',
                brandNames: ['Other Brand'],
              ),
              AdminUser(
                id: 's3',
                shopName: 'Loose Goods',
                phoneNumber: '9000000003',
                role: 'ROLE_SELLER',
                nonBranded: true,
              ),
            ],
          )),
        ),
        BlocProvider<CategoryBloc>(create: (_) => _Categories()),
        BlocProvider<CollectionBloc>(create: (_) => _Collections()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProductDetailsView(
              product: Product(
                id: 'p1',
                title: 'Product',
                sku: 'SKU',
                productCode: 'P1',
                hsnCode: '3808',
                sellerId: 's1',
                sellerName: 'Shop One',
                vendor: 'Shop One',
                brandName: 'Brand1',
              ),
              startInEditMode: true,
              onBack: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    Future<void> pick(String from, String to) async {
      await tester.tap(find.textContaining(from).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(to).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    expect(find.text('Brand Name'), findsOneWidget);

    await pick('Shop One', 'Loose Goods');
    expect(find.text('Brand Name'), findsNothing);

    await pick('Loose Goods', 'Shop Two');
    expect(find.text('Brand Name'), findsOneWidget);
    expect(find.text('Brand1'), findsWidgets);
    expect(find.text('Other Brand'), findsNothing);
  });
}
