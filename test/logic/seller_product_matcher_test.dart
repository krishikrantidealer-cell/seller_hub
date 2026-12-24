import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/models/admin_user.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/models/seller.dart';
import 'package:seller_hub/core/utils/seller_product_matcher.dart';

SellerProfile _seller(String id, {bool nonBranded = false}) => SellerProfile.fromAdminUser(
      AdminUser.fromJson({
        'id': id,
        'phoneNumber': '9000000000',
        'shopName': 'Shop $id',
        'role': 'ROLE_SELLER',
        'nonBranded': nonBranded,
      }),
    );

Product _product(String id, String brand, String sellerId, {bool nonBranded = false}) =>
    Product.fromJson({
      'id': id,
      'title': id,
      'brandName': brand,
      'sellerId': sellerId,
      'nonBranded': nonBranded,
    });

void main() {
  test('one brand with products at two sellers shows under both', () {
    final products = [_product('p1', 'Brand1', 's1'), _product('p2', 'Brand1', 's2')];
    expect(SellerProductMatcher.brandLabelsOf(_seller('s1'), products), ['Brand1 (1)']);
    expect(SellerProductMatcher.brandLabelsOf(_seller('s2'), products), ['Brand1 (1)']);
  });

  test('a product counts for its seller whatever its brand is', () {
    final seller = _seller('s1');
    expect(SellerProductMatcher.matches(seller, _product('p1', 'Any new brand', 's1')), isTrue);
    expect(SellerProductMatcher.matches(seller, _product('p2', '', 's1')), isTrue);
    expect(SellerProductMatcher.matches(seller, _product('p3', 'Brand1', 's2')), isFalse);
  });

  test('products are counted per brand, whatever the spelling', () {
    final products = [
      _product('p1', 'Adama', 's1'),
      _product('p2', 'ADAMA India Private Limited', 's1'),
      _product('p3', 'Brand1', 's1'),
      _product('p4', '', 's1'),
    ];
    expect(SellerProductMatcher.brandLabelsOf(_seller('s1'), products), ['Adama (2)', 'Brand1 (1)']);
    expect(SellerProductMatcher.summary(products), '4 products • 2 brands');
  });

  test('a product never counts for a second seller because of a name on it', () {
    final product = Product.fromJson(const {'id': 'p1', 'title': 'p1', 'sellerId': 's2', 'vendor': 'Shop s1'});
    expect(SellerProductMatcher.matches(_seller('s1'), product), isFalse);
    expect(SellerProductMatcher.matches(_seller('s2'), product), isTrue);
    final unassigned = Product.fromJson(const {'id': 'p2', 'title': 'p2', 'vendor': 'Shop s1'});
    expect(SellerProductMatcher.matches(_seller('s1'), unassigned), isFalse);
  });

  test('a non-branded seller has products but no brands', () {
    final seller = _seller('s1', nonBranded: true);
    final product = _product('p1', 'Old brand', 's1', nonBranded: true);
    expect(product.brandName, isEmpty);
    expect(SellerProductMatcher.matches(seller, product), isTrue);
    expect(SellerProductMatcher.brandLabelsOf(seller, [product]), isEmpty);
  });
}
