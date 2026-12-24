import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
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

class _ProductBloc extends Cubit<ProductState> implements ProductBloc {
  _ProductBloc() : super(const ProductState(status: ProductStatus.loaded));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SellerBloc extends Cubit<AdminUserState> implements SellerBloc {
  _SellerBloc(super.initialState);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthBloc extends Cubit<AuthState> implements AuthBloc {
  _AuthBloc() : super(const AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CategoryBloc extends Cubit<CategoryState> implements CategoryBloc {
  _CategoryBloc() : super(const CategoryState(status: CategoryStatus.loaded));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CollectionBloc extends Cubit<CollectionState> implements CollectionBloc {
  _CollectionBloc() : super(const CollectionState(status: CollectionStatus.loaded));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The product edit screen with stand-in data, and what it saved.
class ProductEditor {
  final WidgetTester tester;
  final List<Product> saves = [];
  final _SellerBloc _sellers;

  ProductEditor._(this.tester, List<AdminUser> sellers) : _sellers = _SellerBloc(_loaded(sellers));

  static AdminUserState _loaded(List<AdminUser> users) =>
      AdminUserState(status: AdminUserStatus.loaded, users: users);

  static Future<ProductEditor> open(
    WidgetTester tester,
    Product product, {
    List<AdminUser> sellers = const [],
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final editor = ProductEditor._(tester, sellers);
    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<ProductBloc>(create: (_) => _ProductBloc()),
        BlocProvider<SellerBloc>(create: (_) => editor._sellers),
        BlocProvider<AuthBloc>(create: (_) => _AuthBloc()),
        BlocProvider<CategoryBloc>(create: (_) => _CategoryBloc()),
        BlocProvider<CollectionBloc>(create: (_) => _CollectionBloc()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ProductDetailsView(
            product: product,
            onBack: () {},
            startInEditMode: true,
            onProductUpdated: (p) {
              editor.saves.add(p);
              return true;
            },
          ),
        ),
      ),
    ));
    await editor.settle();
    return editor;
  }

  /// The screen keeps a loading spinner running, so pumpAndSettle would never return.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The seller list arriving after the screen opened.
  Future<void> loadSellers(List<AdminUser> users) async {
    _sellers.emit(_loaded(users));
    await settle();
  }

  Finder field(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
        matching: find.byType(TextField),
      );

  Future<void> type(String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await settle();
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await settle();
    await tester.tap(finder);
    await settle();
  }

  Future<void> save() => tap(find.text('Save Changes'));
}
