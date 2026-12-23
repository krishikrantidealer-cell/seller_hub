import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/network/api_exception.dart';
import 'package:seller_hub/presentation/dashboard/widgets/app_product_image.dart';
import 'package:seller_hub/presentation/dashboard/widgets/assign_products_to_seller_dialog.dart';

AdminUser _seller(String id, String name, {String pricingModel = 'MARKETPLACE'}) => AdminUser.fromJson({
      'id': id,
      'shopName': name,
      'role': 'ROLE_SELLER',
      'pricingModel': pricingModel,
    });

Product _product(String id, String title, {String sellerId = '', String sellerName = ''}) => Product.fromJson({
      'id': id,
      'title': title,
      'sellerId': sellerId,
      'sellerName': sellerName,
    });

final _products = [
  _product('p1', 'Free product'),
  _product('p2', 'Taken product', sellerId: 's2', sellerName: 'Shop Two'),
  _product('p3', 'Own product', sellerId: 's1', sellerName: 'Shop One'),
];

class _Harness {
  final calls = <String>[];
  int refreshes = 0;
  Object? Function(String productId, int callNumber) failWith = (_, _) => null;

  Future<void> open(WidgetTester tester, {AdminUser? extraSeller}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<int>(
            context: context,
            builder: (_) => AssignProductsToSellerDialog(
              products: _products,
              sellers: [_seller('s1', 'Shop One'), _seller('s2', 'Shop Two'), ?extraSeller],
              rateLimitDelay: const Duration(seconds: 1),
              onAssigned: () => refreshes++,
              onAssign: (productId, sellerId) async {
                calls.add('$productId>$sellerId');
                final error = failWith(productId, calls.length);
                if (error != null) throw error;
                final p = _products.firstWhere((p) => p.id == productId);
                return _product(p.id, p.title, sellerId: sellerId, sellerName: 'Shop One');
              },
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }
}

Future<void> _chooseSeller(WidgetTester tester, String name) async {
  await tester.tap(find.byType(DropdownMenu<AdminUser>));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(MenuItemButton, name).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows every product with its image and current seller', (tester) async {
    await _Harness().open(tester);

    expect(find.byType(AppProductImage), findsNWidgets(3));
    expect(find.text('Seller: No seller'), findsOneWidget);
    expect(find.text('Seller: Shop Two'), findsOneWidget);
    expect(find.text('Choose a seller first'), findsOneWidget);
  });

  testWidgets('moves a product from another seller after a confirmation', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _chooseSeller(tester, 'Shop One');
    expect(find.text('Already with Shop One'), findsOneWidget);

    await tester.tap(find.text('Select these (2)'));
    await tester.pump();
    await tester.tap(find.text('Assign 2 products'));
    await tester.pumpAndSettle();
    expect(h.calls, isEmpty);
    expect(find.text('• Shop Two: 1 product'), findsOneWidget);

    await tester.tap(find.text('Yes, assign'));
    await tester.pumpAndSettle();
    expect(h.calls, ['p1>s1', 'p2>s1']);
    expect(h.refreshes, 1);
    expect(find.byType(AssignProductsToSellerDialog), findsNothing);
  });

  testWidgets('cancelling the confirmation saves nothing', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _chooseSeller(tester, 'Shop One');
    await tester.tap(find.text('Free product'));
    await tester.pump();
    await tester.tap(find.text('Assign 1 product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(h.calls, isEmpty);
    expect(h.refreshes, 0);
  });

  testWidgets('warns that a dealer commission seller resets price and stock', (tester) async {
    await _Harness().open(tester, extraSeller: _seller('s3', 'Dealer Shop', pricingModel: 'DEALER_COMMISSION'));
    await _chooseSeller(tester, 'Dealer Shop');
    await tester.tap(find.text('Free product'));
    await tester.pump();
    await tester.tap(find.text('Assign 1 product'));
    await tester.pumpAndSettle();

    expect(find.textContaining('will be reset to 0'), findsOneWidget);
  });

  testWidgets('waits and retries when the server limits requests', (tester) async {
    final h = _Harness()
      ..failWith = (_, call) => call == 1 ? const ApiException(message: 'Too many', statusCode: 429) : null;
    await h.open(tester);
    await _chooseSeller(tester, 'Shop One');
    await tester.tap(find.text('Free product'));
    await tester.pump();
    await tester.tap(find.text('Assign 1 product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, assign'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.calls.length, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(h.calls, ['p1>s1', 'p1>s1']);
    expect(find.byType(AssignProductsToSellerDialog), findsNothing);
  });

  testWidgets('stays open and names the products that failed', (tester) async {
    final h = _Harness()
      ..failWith = (id, _) => id == 'p2' ? const ApiException(message: 'Server refused', statusCode: 500) : null;
    await h.open(tester);
    await _chooseSeller(tester, 'Shop One');
    await tester.tap(find.text('Select these (2)'));
    await tester.pump();
    await tester.tap(find.text('Assign 2 products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, assign'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Taken product: Server refused'), findsOneWidget);
    expect(find.text('Assign 1 product'), findsOneWidget);
    expect(h.refreshes, 1);
  });
}
