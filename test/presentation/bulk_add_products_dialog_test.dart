import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/models/seller.dart';
import 'package:seller_hub/presentation/dashboard/widgets/app_product_image.dart';
import 'package:seller_hub/presentation/dashboard/widgets/bulk_add_products_dialog.dart';

const _imageUrl = 'https://storage.googleapis.com/bucket/low.webp';

final _seller = SellerProfile.fromAdminUser(AdminUser.fromJson({
  'id': 's1',
  'phoneNumber': '9000000000',
  'shopName': 'essential',
  'role': 'ROLE_SELLER',
}));

Product _product(String id, String title, {String sellerId = '', String sellerName = ''}) => Product.fromJson({
      'id': id,
      'title': title,
      'sellerId': sellerId,
      'sellerName': sellerName,
      'productImages': [
        {'id': 'i', 'lowUrl': _imageUrl},
      ],
    });

Future<List<Product>> _pump(WidgetTester tester, List<Product> products) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final added = <Product>[];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: BulkAddProductsDialog(seller: _seller, catalogProducts: products, onProductsAdded: added.addAll),
    ),
  ));
  await tester.pump();
  return added;
}

void main() {
  testWidgets('does not offer products that belong to another seller', (tester) async {
    await _pump(tester, [
      _product('p1', 'Free product'),
      _product('p2', 'Taken product', sellerId: 's2', sellerName: 'Essential bio crop science'),
      _product('p3', 'Own product', sellerId: 's1', sellerName: 'essential'),
    ]);

    expect(find.text('Free product'), findsOneWidget);
    expect(find.text('Taken product'), findsNothing);
    expect(find.text('Own product'), findsOneWidget);
    expect(find.text('Already Assigned'), findsOneWidget);
    expect(find.text('Select All (1)'), findsOneWidget);
    expect(find.text('Assign from Master Catalog (2)'), findsOneWidget);
  });

  testWidgets('a leftover seller name does not count as an owner', (tester) async {
    await _pump(tester, [_product('p1', 'Named only', sellerName: 'essential')]);

    expect(find.text('Already Assigned'), findsNothing);
    expect(find.text('Select All (1)'), findsOneWidget);
  });

  testWidgets('assigns only the ticked product, keeping its id', (tester) async {
    final added = await _pump(tester, [_product('p1', 'First'), _product('p2', 'Second')]);

    await tester.tap(find.text('Second'));
    await tester.pump();
    await tester.tap(find.text('Assign 1 Products to essential'));
    await tester.pump();

    expect(added.map((p) => p.id), ['p2']);
    expect(added.single.sellerId, 's1');
  });

  testWidgets('shows the product image', (tester) async {
    await _pump(tester, [_product('p1', 'Free product')]);

    expect(tester.widget<AppProductImage>(find.byType(AppProductImage)).imageUrl, _imageUrl);
  });
}
