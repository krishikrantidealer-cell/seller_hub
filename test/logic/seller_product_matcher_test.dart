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
    expect(SellerProductMatcher.brandsOf(_seller('s1'), products), ['Brand1']);
    expect(SellerProductMatcher.brandsOf(_seller('s2'), products), ['Brand1']);
  });

  test('a product counts for its seller whatever its brand is', () {
    final seller = _seller('s1');
    expect(SellerProductMatcher.matches(seller, _product('p1', 'Any new brand', 's1')), isTrue);
    expect(SellerProductMatcher.matches(seller, _product('p2', '', 's1')), isTrue);
    expect(SellerProductMatcher.matches(seller, _product('p3', 'Brand1', 's2')), isFalse);
  });

  test('a non-branded seller has products but no brands', () {
    final seller = _seller('s1', nonBranded: true);
    final product = _product('p1', 'Old brand', 's1', nonBranded: true);
    expect(product.brandName, isEmpty);
    expect(SellerProductMatcher.matches(seller, product), isTrue);
    expect(SellerProductMatcher.brandsOf(seller, [product]), isEmpty);
  });
}
