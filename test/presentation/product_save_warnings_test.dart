import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/utils/product_save_checks.dart';
import 'package:seller_hub/presentation/dashboard/widgets/product_save_warnings_dialog.dart';

import 'product_editor_harness.dart';

void main() {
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

    const seller = AdminUser(
      id: 's1',
      shopName: 'Patel Agro',
      phoneNumber: '9876543210',
      role: 'ROLE_SELLER',
      pricingModel: 'DEALER_COMMISSION',
    );

    testWidgets('a wrong MRP is saved only after "Save anyway"', (tester) async {
      final editor = await ProductEditor.open(tester, saved, sellers: const [seller]);
      await editor.type('Printed MRP (₹) *', '9000');
      await editor.save();
      expect(find.text('Please check before saving'), findsOneWidget);

      await tester.tap(find.text('Go back and fix'));
      await editor.settle();
      expect(editor.saves, isEmpty);
      expect(find.text('Save Changes'), findsOneWidget);

      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 550)));
      await editor.save();
      await tester.tap(find.text('Save anyway'));
      await editor.settle();
      expect(editor.saves.single.variants.single.printedMrp, 9000);
    });

    testWidgets('a normal MRP is saved without a dialog', (tester) async {
      final editor = await ProductEditor.open(tester, saved, sellers: const [seller]);
      await editor.type('Printed MRP (₹) *', '1600');
      await editor.save();
      expect(find.text('Please check before saving'), findsNothing);
      expect(editor.saves.single.variants.single.printedMrp, 1600);
    });

    testWidgets('moving to a dealer commission seller is saved only after "Save anyway"',
        (tester) async {
      final editor = await ProductEditor.open(
        tester,
        saved.copyWith(sellerId: 's0', sellerName: 'Old Seller'),
        sellers: const [seller],
      );
      await editor.tap(find.byIcon(Icons.storefront_rounded).first);
      await editor.tap(find.text('Patel Agro').last);
      await editor.save();
      expect(find.text('New seller'), findsOneWidget);
      expect(find.textContaining('to 0'), findsOneWidget);
      expect(editor.saves, isEmpty);

      await editor.tap(find.text('Save anyway'));
      expect(editor.saves.single.sellerId, 's1');
    });
  });
}
