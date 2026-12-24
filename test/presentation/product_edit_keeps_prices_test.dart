import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';

import 'product_editor_harness.dart';

const _marketplaceSeller = AdminUser(
  id: 's1',
  shopName: 'Patel Agro',
  phoneNumber: '9876543210',
  role: 'ROLE_SELLER',
  pricingModel: 'MARKETPLACE',
);

const _dealer = AdminUser(
  id: 's2',
  shopName: 'Dealer Agro',
  phoneNumber: '9876543211',
  role: 'ROLE_SELLER',
  pricingModel: 'DEALER_COMMISSION',
  commissionPercentage: 10,
);

/// Numbers with paise, none of them what the price formula or the courier slabs would give.
const _small = ProductVariant(
  id: 'v1',
  sku: 'S1-V1',
  isDefault: true,
  label: '250 ml (250ml x 1)',
  packSize: 250,
  unit: 'ml',
  displayRate: 1230.59,
  printedMrp: 1500.75,
  swg: 910.4,
  commissionPercentage: 5.5,
  courierCharges: 82.13,
  codCharge: 45.5,
  gstPercentage: 18,
  stock: 5,
  productWeight: 400.4,
  dimensions: ProductDimensions(length: 10.5, width: 5.25, height: 4.4),
  shippedBy: 'essentialbiocropscience',
  shippingThrough: 'Shipping through Courier',
  paymentMethod: 'BOTH',
);

final _large = _small.copyWith(
  id: 'v2',
  sku: 'S1-V2',
  isDefault: false,
  label: '750 ml (250ml x 3)',
  packQuantity: 3,
  displayRate: 3000.49,
  printedMrp: 4400.25,
  swg: 2500.6,
  commissionPercentage: 7.25,
  courierCharges: 0,
  codCharge: 0,
  gstPercentage: 5,
  stock: 7,
  productWeight: 900.6,
);

Product _product({String sellerId = 's1', bool isMarketplace = true}) => Product(
      id: 'p1',
      title: 'Clora',
      sellerId: sellerId,
      sellerName: 'Patel Agro',
      hsnCode: '3808',
      category: 'Fungicides',
      gst: 12.5,
      ratings: 4.37,
      isAvailable: true,
      isMarketplace: isMarketplace,
      variants: [_small, _large],
    );

void _expectSamePack(ProductVariant actual, ProductVariant saved) =>
    expect(actual.toAdminPayload(), saved.toAdminPayload());

void main() {
  testWidgets('saving without an edit keeps every number, paise included', (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await editor.save();
    final saved = editor.saves.single;
    expect(saved.variants.first.displayRate, 1230.59);
    _expectSamePack(saved.variants.first, _small);
    _expectSamePack(saved.variants.last, _large);
    expect(saved.gst, 12.5);
    expect(saved.ratings, 4.37);
  });

  testWidgets('changing only the name keeps every number', (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && w.controller?.text == 'Clora').first,
      'Clora Gold',
    );
    await editor.settle();
    await editor.save();
    expect(editor.saves.single.title, 'Clora Gold');
    _expectSamePack(editor.saves.single.variants.first, _small);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('switching between packs keeps every number', (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await editor.tap(find.text(_large.label).first);
    expect(find.text('Editing SKU #2'), findsOneWidget);
    await editor.tap(find.text(_small.label).first);
    expect(find.text('Editing SKU #1'), findsOneWidget);
    await editor.save();
    _expectSamePack(editor.saves.single.variants.first, _small);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('a new Seller Will Get recalculates only that pack', (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await editor.type('Seller Will Get (SWG ₹)', '1000');
    await editor.save();
    final pack = editor.saves.single.variants.first;
    // (1000 + 82.13 + 45.5) / (1 - 5.5%) = 1193.26
    expect(pack.displayRate, 1193);
    expect(pack.swg, 1000);
    expect(pack.courierCharges, 82.13);
    expect(pack.codCharge, 45.5);
    expect(pack.commissionPercentage, 5.5);
    expect(pack.printedMrp, 1500.75);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('a pack without courier or COD charge stores the ones its new price uses',
      (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await editor.tap(find.text(_large.label).first);
    await editor.type('Seller Will Get (SWG ₹)', '3000');
    await editor.save();
    final pack = editor.saves.single.variants.last;
    // Courier for 900.6 g is 190 and COD is 60: (3000 + 190 + 60) / (1 - 7.25%) = 3504.04
    expect(pack.displayRate, 3504);
    expect(pack.courierCharges, 190);
    expect(pack.codCharge, 60);
    _expectSamePack(editor.saves.single.variants.first, _small);
  });

  testWidgets('typing a number and undoing it keeps the saved one', (tester) async {
    final editor = await ProductEditor.open(tester, _product(), sellers: const [_marketplaceSeller]);
    await editor.type('Printed MRP (₹) *', '1600');
    await editor.type('Printed MRP (₹) *', '1500.75');
    await editor.save();
    _expectSamePack(editor.saves.single.variants.first, _small);
  });

  testWidgets('a dealer product keeps its numbers when the sellers load late', (tester) async {
    final editor = await ProductEditor.open(tester, _product(sellerId: 's2'));
    await editor.loadSellers(const [_dealer]);
    await editor.save();
    _expectSamePack(editor.saves.single.variants.first, _small);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('a dealer product keeps its numbers when the sellers are already loaded',
      (tester) async {
    final editor = await ProductEditor.open(
      tester,
      _product(sellerId: 's2', isMarketplace: false),
      sellers: const [_dealer],
    );
    await editor.save();
    _expectSamePack(editor.saves.single.variants.first, _small);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('a new dealer price recalculates what the seller gets', (tester) async {
    final editor = await ProductEditor.open(
      tester,
      _product(sellerId: 's2', isMarketplace: false),
      sellers: const [_dealer],
    );
    await editor.type('Selling Rate (₹) *', '1000');
    await editor.save();
    final pack = editor.saves.single.variants.first;
    expect(pack.displayRate, 1000);
    expect(pack.commissionPercentage, 10);
    expect(pack.swg, 900);
    _expectSamePack(editor.saves.single.variants.last, _large);
  });

  testWidgets('a new weight does not change what a dealer gets', (tester) async {
    final editor = await ProductEditor.open(
      tester,
      _product(sellerId: 's2', isMarketplace: false),
      sellers: const [_dealer],
    );
    await editor.type('Weight (g)', '450');
    await editor.save();
    final pack = editor.saves.single.variants.first;
    expect(pack.productWeight, 450);
    expect(pack.displayRate, 1230.59);
    expect(pack.swg, 910.4);
    expect(pack.commissionPercentage, 5.5);
  });
}
