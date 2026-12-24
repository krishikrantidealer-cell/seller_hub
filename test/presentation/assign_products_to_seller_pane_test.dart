import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/network/api_exception.dart';
import 'package:seller_hub/presentation/dashboard/widgets/app_product_image.dart';
import 'package:seller_hub/presentation/dashboard/widgets/assign_products_to_seller_pane.dart';

AdminUser _seller(String id, String name, {String pricingModel = 'MARKETPLACE'}) => AdminUser.fromJson({
      'id': id,
      'shopName': name,
      'role': 'ROLE_SELLER',
      'pricingModel': pricingModel,
    });

Product _product(String id, String title, {String sellerId = '', String sellerName = '', String brand = ''}) => Product.fromJson({
      'id': id,
      'title': title,
      'sellerId': sellerId,
      'sellerName': sellerName,
      'brandName': brand,
    });

final _products = [
  _product('p1', 'Free product'),
  _product('p2', 'Taken product', sellerId: 's2', sellerName: 'Shop Two'),
  _product('p3', 'Own product', sellerId: 's1', sellerName: 'Shop One'),
];

class _Harness {
  final calls = <String>[];
  final saving = <bool>[];
  int refreshes = 0;
  Object? Function(String productId, int callNumber) failWith = (_, _) => null;

  Future<void> open(WidgetTester tester, {AdminUser? seller, List<Product>? products}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AssignProductsToSellerPane(
          products: products ?? _products,
          seller: seller ?? _seller('s1', 'Shop One'),
          rateLimitDelay: const Duration(seconds: 1),
          onAssigned: () => refreshes++,
          onSavingChanged: saving.add,
          onAssign: (productId, sellerId) async {
            calls.add('$productId>$sellerId');
            final error = failWith(productId, calls.length);
            if (error != null) throw error;
            final p = (products ?? _products).firstWhere((p) => p.id == productId);
            return _product(p.id, p.title, sellerId: sellerId, sellerName: 'Shop One', brand: p.brandName);
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }
}

Future<void> _pickBoth(WidgetTester tester) async {
  await tester.tap(find.text('No seller yet (1)'));
  await tester.pump();
  await tester.tap(find.text('Free product'));
  await tester.pump();
  await tester.tap(find.text('With other sellers (1)'));
  await tester.pump();
  await tester.tap(find.text('Taken product'));
  await tester.pump();
}

Future<void> _pickFree(WidgetTester tester) async {
  await tester.tap(find.text('No seller yet (1)'));
  await tester.pump();
  await tester.tap(find.text('Select all (1)'));
  await tester.pump();
  await tester.tap(find.text('Assign 1 product'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens on the products of the seller, without tick boxes or ordering', (tester) async {
    await _Harness().open(tester);

    expect(find.text('Shop One'), findsOneWidget);
    expect(find.text('Own product'), findsOneWidget);
    expect(find.text('Free product'), findsNothing);
    expect(find.byType(AppProductImage), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.byType(ReorderableListView), findsNothing);
  });

  testWidgets('assigns products from both lists after a confirmation', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _pickBoth(tester);
    expect(find.text('Seller: Shop Two'), findsOneWidget);

    await tester.tap(find.text('Assign 2 products'));
    await tester.pumpAndSettle();
    expect(h.calls, isEmpty);
    expect(find.text('• Shop Two: 1 product'), findsOneWidget);

    await tester.tap(find.text('Yes, assign'));
    await tester.pumpAndSettle();
    expect(h.calls, ['p1>s1', 'p2>s1']);
    expect(h.saving, [true, false]);
    expect(h.refreshes, 1);
    expect(find.text('With this seller (3)'), findsOneWidget);
    expect(find.text('Assigned 2 products to Shop One.'), findsOneWidget);
  });

  testWidgets('a whole brand can be ticked and moved, and the counts follow', (tester) async {
    final h = _Harness();
    await h.open(tester, products: [
      _product('p1', 'Free product', brand: 'B1'),
      _product('p4', 'Second B1 product', brand: 'B1'),
      _product('p5', 'B2 product', brand: 'B2'),
      _product('p3', 'Own product', sellerId: 's1', sellerName: 'Shop One', brand: 'B1'),
    ]);
    expect(find.text('1 product • 1 brand'), findsOneWidget);
    expect(find.text('B1 (1)'), findsOneWidget);

    await tester.tap(find.text('No seller yet (3)'));
    await tester.pump();
    expect(find.text('B2 (1)'), findsNothing);
    await tester.tap(find.text('Choose a brand (2)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'b1');
    await tester.pumpAndSettle();
    expect(find.text('B2'), findsNothing);
    await tester.tap(find.text('B1'));
    await tester.pumpAndSettle();
    expect(find.text('Brand: B1'), findsOneWidget);
    expect(find.text('B2 product'), findsNothing);
    await tester.tap(find.text('Select all (2)'));
    await tester.pump();
    await tester.tap(find.text('Assign 2 products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, assign'));
    await tester.pumpAndSettle();

    expect(h.calls, ['p1>s1', 'p4>s1']);
    expect(find.text('3 products • 1 brand'), findsOneWidget);
  });

  testWidgets('shows pages, and selecting all covers every page', (tester) async {
    await _Harness().open(tester, products: [
      for (var i = 1; i <= 45; i++) _product('n$i', 'Item ${'$i'.padLeft(2, '0')}', brand: 'B${i % 2}'),
    ]);
    await tester.tap(find.text('No seller yet (45)'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 - 20 of 45 products'), findsOneWidget);
    expect(find.text('Item 01'), findsOneWidget);

    await tester.tap(find.byTooltip('Last Page'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 41 - 45 of 45 products'), findsOneWidget);
    expect(find.text('Item 41'), findsOneWidget);
    expect(find.text('Item 01'), findsNothing);

    await tester.tap(find.text('Select all (45)'));
    await tester.pumpAndSettle();
    expect(find.text('Assign 45 products'), findsOneWidget);

    await tester.tap(find.text('Choose a brand (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B0'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 - 20 of 22 products'), findsOneWidget);
    await tester.tap(find.text('Show all brands'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 - 20 of 45 products'), findsOneWidget);
  });

  testWidgets('searches from the button or Enter, and clearing shows everything', (tester) async {
    await _Harness().open(tester, products: [
      for (var i = 1; i <= 25; i++) _product('n$i', 'Item ${'$i'.padLeft(2, '0')}', sellerId: 's1'),
    ]);
    await tester.tap(find.byTooltip('Next Page'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'item 07');
    await tester.pumpAndSettle();
    expect(find.text('Showing 21 - 25 of 25 products'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 - 1 of 1 products'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 - 20 of 25 products'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'item 08');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Item 08'), findsOneWidget);
    expect(find.text('Item 07'), findsNothing);
  });

  testWidgets('opening another seller clears the ticks', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _pickBoth(tester);
    await h.open(tester, seller: _seller('s2', 'Shop Two'));

    expect(find.text('Taken product'), findsOneWidget);
    expect(find.textContaining('Assign 2'), findsNothing);
    expect(find.textContaining('Assign 1'), findsNothing);
  });

  testWidgets('a seller without products is told how to add them', (tester) async {
    await _Harness().open(tester, seller: _seller('s9', 'New Shop'));
    expect(find.text('This seller has no products yet.'), findsOneWidget);
  });

  testWidgets('cancelling the confirmation saves nothing', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _pickFree(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(h.calls, isEmpty);
    expect(h.refreshes, 0);
  });

  testWidgets('warns that a dealer commission seller resets price and stock', (tester) async {
    await _Harness().open(tester, seller: _seller('s3', 'Dealer Shop', pricingModel: 'DEALER_COMMISSION'));
    await _pickFree(tester);

    expect(find.textContaining('will be reset to 0'), findsOneWidget);
  });

  testWidgets('waits and retries when the server limits requests', (tester) async {
    final h = _Harness()
      ..failWith = (_, call) => call == 1 ? const ApiException(message: 'Too many', statusCode: 429) : null;
    await h.open(tester);
    await _pickFree(tester);
    await tester.tap(find.text('Yes, assign'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.calls.length, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(h.calls, ['p1>s1', 'p1>s1']);
    expect(find.text('Assigned 1 product to Shop One.'), findsOneWidget);
  });

  testWidgets('names the products that failed and keeps them ticked', (tester) async {
    final h = _Harness()
      ..failWith = (id, _) => id == 'p2' ? const ApiException(message: 'Server refused', statusCode: 500) : null;
    await h.open(tester);
    await _pickBoth(tester);
    await tester.tap(find.text('Assign 2 products'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, assign'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Taken product: Server refused'), findsOneWidget);
    expect(find.text('Assign 1 product'), findsOneWidget);
    expect(h.refreshes, 1);
  });
}
