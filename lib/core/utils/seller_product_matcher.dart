import '../models/product.dart';
import '../models/seller.dart';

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

  /// Brands of the products assigned to [seller], one name per brand, in alphabetical order.
  static List<String> brandsOf(SellerProfile seller, Iterable<Product> products) {
    if (seller.nonBranded) return const [];
    final byKey = <String, String>{};
    for (final p in products) {
      final key = canonicalKey(p.brandName);
      if (key.isNotEmpty && matches(seller, p)) byKey.putIfAbsent(key, () => p.brandName.trim());
    }
    return byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  static bool matches(SellerProfile seller, Product p) {
    bool isSameSeller = false;
    if (seller.id.isNotEmpty && p.sellerId == seller.id) {
      isSameSeller = true;
    } else if (seller.sellerCode.isNotEmpty && p.sellerId == seller.sellerCode) {
      isSameSeller = true;
    } else {
      final aliases = <String>{
        for (final c in [seller.tradeName, seller.companyName, seller.contactPerson])
          if (canonicalKey(c).isNotEmpty) canonicalKey(c),
      };
      if (aliases.isNotEmpty) {
        for (final raw in [p.sellerName, p.vendor]) {
          final k = canonicalKey(raw);
          if (k.isNotEmpty && aliases.contains(k)) {
            isSameSeller = true;
            break;
          }
        }
      }
    }

    return isSameSeller;
  }
}
