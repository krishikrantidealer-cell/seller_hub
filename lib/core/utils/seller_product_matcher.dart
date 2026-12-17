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
    return compact;
  }

  static bool matches(SellerProfile seller, Product p) {
    if (seller.id.isNotEmpty && p.sellerId == seller.id) return true;
    if (seller.sellerCode.isNotEmpty && p.sellerId == seller.sellerCode) return true;

    final aliases = <String>{
      for (final c in [seller.tradeName, seller.companyName, seller.brandName, seller.contactPerson])
        if (canonicalKey(c).isNotEmpty) canonicalKey(c),
    };
    if (aliases.isEmpty) return false;

    for (final raw in [p.sellerName, p.vendor, p.brandName]) {
      final k = canonicalKey(raw);
      if (k.isNotEmpty && aliases.contains(k)) return true;
    }
    return false;
  }
}
