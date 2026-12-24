import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/utils/product_save_checks.dart';

ProductVariant pack(
  String label,
  double mrp,
  double price, {
  String id = '',
  int size = 1000,
  String unit = 'ml',
  int quantity = 1,
}) => ProductVariant(
  id: id.isEmpty ? label : id,
  label: label,
  printedMrp: mrp,
  displayRate: price,
  packSize: size,
  unit: unit,
  packQuantity: quantity,
);

Product product(List<ProductVariant> packs, {String title = 'Saaf Fungicide', bool shown = true}) =>
    Product(id: 'p1', title: title, isAvailable: shown, variants: packs);

List<String> check(Product updated, {Product? original}) =>
    checkProductBeforeSave(original: original, updated: updated).map((w) => '$w').toList();

void main() {
  group('MRP against the selling price', () {
    test('warns when the MRP is more than 2 times the price', () {
      final result = check(product([pack('Clora 300 ml', 9000, 1199, size: 300)]));
      expect(result, ['Clora 300 ml: The MRP ₹9000 is 7.5 times the selling price ₹1199.']);
    });

    test('is quiet for a normal MRP and for exactly 2 times', () {
      expect(check(product([pack('5 KG', 4500, 4096, size: 1, unit: 'kg', quantity: 5)])), isEmpty);
      expect(check(product([pack('1 Ltr', 2000, 1000)])), isEmpty);
    });

    test('warns when the MRP is below the price, not when equal', () {
      expect(check(product([pack('1 Ltr', 900, 1000.5)])), [
        '1 Ltr: The MRP ₹900 is below the selling price ₹1000.50.',
      ]);
      expect(check(product([pack('1 Ltr', 1000, 1000)])), isEmpty);
    });
  });

  group('MRP per piece', () {
    test('warns once when two packs of the same size differ', () {
      // Gibrax Phytozyme: the same 5 x 1 Ltr pack at two MRPs.
      final result = check(product([
        pack('5 Ltr (1 Ltr x 5)', 6975, 5000, id: 'a', quantity: 5),
        pack('5 Litre (1000 ml x 5)', 13950, 7000, id: 'b', quantity: 5),
      ]));
      expect(result, hasLength(1));
      expect(result.single, contains('₹1395 per piece, but ₹2790 per piece'));
    });

    test('compares a changed pack with an unchanged one', () {
      final saved = [
        pack('90 ml', 1075, 665, size: 90),
        pack('270 ml', 3225, 1773, size: 90, quantity: 3),
      ];
      final edited = [saved.first, saved.last.copyWith(printedMrp: 3500, displayRate: 1800)];
      expect(check(product(edited), original: product(saved)), isEmpty);

      final wrong = [saved.first, saved.last.copyWith(printedMrp: 5000, displayRate: 3000)];
      expect(check(product(wrong), original: product(saved)).single, startsWith('270 ml: The MRP comes to'));
    });

    test('treats 1 kg as 1000 g and 1 ltr as 1000 ml, but not kg as ltr', () {
      List<String> both(String unitA, int sizeA, String unitB, int sizeB) => check(product([
        pack('A', 1000, 900, unit: unitA, size: sizeA),
        pack('B', 1500, 1400, unit: unitB, size: sizeB),
      ]));
      expect(both('kg', 1, 'gm', 1000), hasLength(1));
      expect(both('Ltr', 1, 'ml', 1000), hasLength(1));
      expect(both('kg', 1, 'ltr', 1), isEmpty);
      expect(both('ml', 250, 'ml', 1000), isEmpty);
    });

    test('allows a difference of 25%', () {
      expect(check(product([pack('A', 1000, 900), pack('B', 1250, 900)])), isEmpty);
      expect(check(product([pack('A', 1000, 900), pack('B', 1251, 900)])), hasLength(1));
    });
  });

  test('old packs that were not changed are left alone', () {
    final saved = product([pack('A', 9000, 1199), pack('B', 100, 90)]);
    expect(check(saved.copyWith(description: 'New text'), original: saved), isEmpty);

    // Changing only the price of a pack checks that pack.
    final repriced = product([pack('A', 9000, 1200), pack('B', 100, 90)]);
    expect(check(repriced, original: saved), hasLength(2));
  });

  group('empty price or MRP', () {
    test('warns for a pack that had a price', () {
      final saved = product([pack('A', 100, 90)], shown: false);
      final cleared = product([pack('A', 0, 0)], shown: false);
      expect(check(cleared, original: saved), ['A: The selling price and the MRP are 0 or empty.']);
    });

    test('warns for a product shown on the website', () {
      expect(check(product([pack('A', 0, 90)])), ['A: The MRP is 0 or empty.']);
      expect(check(product([pack('A', 100, 0)])), ['A: The selling price is 0 or empty.']);
    });

    test('is quiet for a hidden product that never had a price', () {
      final hidden = product([pack('A', 0, 0)], shown: false);
      expect(check(hidden, original: hidden), isEmpty);
    });
  });

  group('offers in the name', () {
    for (final name in [
      'Saaf (Buy 1 Get 1)',
      'BUY 2 GET 1 Neem Oil',
      'Buy One Get One Neem Oil',
      'Buy1Get1 Neem Oil',
      'Neem Oil B1G1',
      'Neem Oil BOGO',
      'Neem Oil 20% Off',
      'Neem Oil + Spray Pump Free',
      'Free Gloves with Neem Oil',
    ]) {
      test('finds one in "$name"', () => expect(nameHasOffer(name), isTrue));
    }

    for (final name in [
      'Chlorine-Free Potash',
      'Silicon-free Spreader',
      'Silicon Free Spreader',
      'Residue–Free Neem Oil',
      'Free Flowing Sulphur Powder',
      'Free Amino Acids 40%',
      'Freedom Herbicide',
      'Mancozeb 75% WP',
      'Offset 50% SC',
    ]) {
      test('finds none in "$name"', () => expect(nameHasOffer(name), isFalse));
    }

    test('warns only when the name is new or changed', () {
      final saved = product([pack('A', 100, 90)], title: 'Saaf Buy 1 Get 1');
      expect(check(saved, original: saved), isEmpty);
      expect(check(saved), hasLength(1));
      expect(check(saved, original: product(saved.variants)), hasLength(1));
    });
  });

  group('new dealer commission seller', () {
    Product product(String sellerId) => Product(
          title: 'Clora',
          sellerId: sellerId,
          sellerName: 'Patel Agro',
          variants: const [ProductVariant(id: 'v1', label: '300 ml', displayRate: 1199, printedMrp: 1500)],
        );

    List<ProductSaveWarning> check(String? from, String to, {bool dealer = true}) =>
        checkProductBeforeSave(
          original: from == null ? null : product(from),
          updated: product(to),
          sellerIsDealer: dealer,
        );

    test('warns that a move sets prices, MRP and stock to 0', () {
      final message = check('s0', 's1').single.message;
      expect(message, contains('selling price, MRP and stock of all packs to 0'));
      expect(message, contains('off the website'));
      expect(message, isNot(contains('just typed')));
    });

    test('warns that prices typed on the first save are lost', () {
      expect(check('', 's1').single.message, contains('just typed'));
    });

    test('stays quiet for the same seller, a marketplace seller and a new product', () {
      expect(check('s1', 's1'), isEmpty);
      expect(check('s0', 's1', dealer: false), isEmpty);
      expect(check(null, 's1'), isEmpty);
    });
  });
}
