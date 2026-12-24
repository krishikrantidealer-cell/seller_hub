import '../models/product.dart';
import '../models/seller.dart';

/// A brand and how many products have it. [key] is the same for every spelling of the brand.
typedef BrandCount = ({String key, String name, int count});

class SellerProductMatcher {
  static String canonicalKey(String raw) {
    final compact = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.isEmpty) return '';
    if (compact.contains('ebs') || compact.contains('essential bio')) return 'ebs';
    if (compact == 'bayer' || compact == 'bayer cropscience ltd' || compact == 'bayer crop science ltd') {
      return 'bayer';
    }
    if (compact == 'syngenta' || compact == 'syngenta india ltd') return 'syngenta';
    if (compact == 'adama' || compact == 'adama india private limited') return 'adama';
    return compact
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  /// Brands of [products] with the number of products of each, in alphabetical order.
  /// Products without a brand are not counted.
  static List<BrandCount> brandCounts(Iterable<Product> products) {
    final byKey = <String, BrandCount>{};
    for (final p in products) {
      final key = canonicalKey(p.brandName);
      if (key.isEmpty) continue;
      byKey.update(
        key,
        (b) => (key: key, name: b.name, count: b.count + 1),
        ifAbsent: () => (key: key, name: p.brandName.trim(), count: 1),
      );
    }
    return byKey.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// For example "50 products • 2 brands".
  static String summary(Iterable<Product> products) {
    final brands = brandCounts(products).length;
    return [
      '${products.length} product${products.length == 1 ? '' : 's'}',
      if (brands > 0) '$brands brand${brands == 1 ? '' : 's'}',
    ].join(' • ');
  }

  /// Brands of the products assigned to [seller], e.g. "Adama (12)".
  static List<String> brandLabelsOf(SellerProfile seller, Iterable<Product> products) {
    if (seller.nonBranded) return const [];
    return [
      for (final b in brandCounts(products.where((p) => matches(seller, p)))) '${b.name} (${b.count})',
    ];
  }

  /// A product belongs to one seller only: the one it is assigned to. Names are not
  /// compared, because two sellers can have similar names and would share the product.
  static bool matches(SellerProfile seller, Product p) =>
      p.sellerId.isNotEmpty && (p.sellerId == seller.id || p.sellerId == seller.sellerCode);
}
