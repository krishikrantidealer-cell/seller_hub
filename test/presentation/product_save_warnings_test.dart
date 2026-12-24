import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/utils/product_save_checks.dart';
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
import 'package:seller_hub/presentation/dashboard/widgets/product_save_warnings_dialog.dart';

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

void main() {
  void useDesktopSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('dialog', () {
    const warnings = [
      ProductSaveWarning(message: 'The product name contains an offer.'),
      ProductSaveWarning(pack: 'Clora 300 ml', message: 'The MRP is 7.5 times the selling price.'),
    ];

    Future<List<bool>> open(WidgetTester tester, List<ProductSaveWarning> list) async {
      final answers = <bool>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(await confirmProductSaveWarnings(context, list)),
            child: const Text('Save'),
          ),
        ),
      ));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('lists every problem with its pack', (tester) async {
      final answers = await open(tester, warnings);
      expect(find.text('Product name'), findsOneWidget);
      expect(find.text('Clora 300 ml'), findsOneWidget);
      expect(find.text('The MRP is 7.5 times the selling price.'), findsOneWidget);

      await tester.tap(find.text('Save anyway'));
      await tester.pumpAndSettle();
      expect(answers, [true]);
    });

    testWidgets('going back or closing it does not save', (tester) async {
      var answers = await open(tester, warnings);
      await tester.tap(find.text('Go back and fix'));
      await tester.pumpAndSettle();
      expect(answers, [false]);

      answers = await open(tester, warnings);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(answers, [false]);
    });

    testWidgets('does not open when nothing is wrong', (tester) async {
      final answers = await open(tester, const []);
      expect(find.byType(AlertDialog), findsNothing);
      expect(answers, [true]);
    });
  });

  group('product edit screen', () {
    // A dealer product: its selling price is typed, not worked out from other fields.
    final saved = Product(
      id: 'p1',
      title: 'Clora',
      sellerId: 's1',
      sellerName: 'Patel Agro',
      hsnCode: '3808',
      category: 'Fungicides',
      isAvailable: true,
      isMarketplace: false,
      variants: const [
        ProductVariant(
          id: 'v1',
          sku: 'S1-V1',
          label: '300 ml (300ml x 1)',
          packSize: 300,
          unit: 'ml',
          displayRate: 1199,
          printedMrp: 1500,
          stock: 5,
          productWeight: 400,
          shippingThrough: 'Shipping through Courier',
          paymentMethod: 'BOTH',
        ),
      ],
    );

    // The screen keeps a loading spinner running, so pumpAndSettle would never return.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<List<Product>> openEditor(WidgetTester tester) async {
      useDesktopSize(tester);
      final updates = <Product>[];
      await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider<ProductBloc>(create: (_) => _ProductBloc()),
          BlocProvider<SellerBloc>(
            create: (_) => _SellerBloc(const AdminUserState(
              status: AdminUserStatus.loaded,
              users: [
                AdminUser(
                  id: 's1',
                  shopName: 'Patel Agro',
                  phoneNumber: '9876543210',
                  role: 'ROLE_SELLER',
                  pricingModel: 'DEALER_COMMISSION',
                ),
              ],
            )),
          ),
          BlocProvider<AuthBloc>(create: (_) => _AuthBloc()),
          BlocProvider<CategoryBloc>(create: (_) => _CategoryBloc()),
          BlocProvider<CollectionBloc>(create: (_) => _CollectionBloc()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ProductDetailsView(
              product: saved,
              onBack: () {},
              startInEditMode: true,
              onProductUpdated: (p) {
                updates.add(p);
                return true;
              },
            ),
          ),
        ),
      ));
      await settle(tester);
      return updates;
    }

    Future<void> tapSave(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Save Changes'));
      await settle(tester);
      await tester.tap(find.text('Save Changes'));
      await settle(tester);
    }

    Future<void> saveWithMrp(WidgetTester tester, String mrp) async {
      final field = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == '1500');
      await tester.ensureVisible(field);
      await tester.enterText(field, mrp);
      await settle(tester);
      await tapSave(tester);
    }

    testWidgets('a wrong MRP is saved only after "Save anyway"', (tester) async {
      final updates = await openEditor(tester);
      await saveWithMrp(tester, '9000');
      expect(find.text('Please check before saving'), findsOneWidget);

      await tester.tap(find.text('Go back and fix'));
      await settle(tester);
      expect(updates, isEmpty);
      expect(find.text('Save Changes'), findsOneWidget);

      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 550)));
      await tapSave(tester);
      await tester.tap(find.text('Save anyway'));
      await settle(tester);
      expect(updates.single.variants.single.printedMrp, 9000);
    });

    testWidgets('a normal MRP is saved without a dialog', (tester) async {
      final updates = await openEditor(tester);
      await saveWithMrp(tester, '1600');
      expect(find.text('Please check before saving'), findsNothing);
      expect(updates.single.variants.single.printedMrp, 1600);
    });
  });
}
