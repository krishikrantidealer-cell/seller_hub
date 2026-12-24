import '../models/product.dart';

/// One thing that looks wrong in a product about to be saved. It never blocks the save.
class ProductSaveWarning {
  /// Name of the pack it is about; null when it is about the whole product.
  final String? pack;

  /// Heading in the dialog: the pack's name, or what else it is about.
  final String heading;
  final String message;

  const ProductSaveWarning({this.pack, String heading = 'Product name', required this.message})
      : heading = pack ?? heading;

  @override
  String toString() => pack == null ? message : '$pack: $message';
}

/// An MRP above this many times the selling price is unusual.
const double kMaxMrpToPriceRatio = 2;

/// MRPs of one bottle or packet may differ this much between packs of the same size.
const double kMaxPerPieceMrpRatio = 1.25;

/// Lists what looks wrong in [updated], compared with the saved [original] (null for a new
/// product). Old data is left alone: MRP rules look only at packs whose price or MRP changed,
/// and the name rule only at a new or changed name.
///
/// [sellerIsDealer] says that the product's seller has the dealer commission model. The backend
/// empties every pack when a saved product gets such a seller, also the prices sent with it.
List<ProductSaveWarning> checkProductBeforeSave({
  Product? original,
  required Product updated,
  bool sellerIsDealer = false,
}) {
  final warnings = <ProductSaveWarning>[];

  if (sellerIsDealer && original != null && original.sellerId != updated.sellerId) {
    final typed = original.sellerId.isEmpty ? ', including the prices you just typed' : '';
    warnings.add(ProductSaveWarning(
      heading: 'New seller',
      message: '${updated.sellerName} is a dealer commission seller. Saving sets the '
          'selling price, MRP and stock of all packs to 0$typed, and takes the product off the '
          'website. After saving, open the product again and enter them.',
    ));
  }

  if (nameHasOffer(updated.title) && updated.title.trim() != original?.title.trim()) {
    warnings.add(const ProductSaveWarning(
      message: 'The product name contains an offer. Names go to Google and Meta, '
          'which can reject products with offers in the name.',
    ));
  }

  final packs = updated.variants;
  final shownOnWebsite = updated.isAvailable || (original?.isAvailable ?? false);
  final reportedPairs = <String>{};

  for (var i = 0; i < packs.length; i++) {
    final pack = packs[i];
    final saved = _savedPack(original, pack);
    final name = _packName(pack, i);
    final price = pack.displayRate;
    final mrp = pack.printedMrp;

    if (price <= 0 || mrp <= 0) {
      final hadPrice = saved != null && (saved.displayRate > 0 || saved.printedMrp > 0);
      if (hadPrice || shownOnWebsite) {
        final what = price <= 0 && mrp <= 0
            ? 'The selling price and the MRP are'
            : (price <= 0 ? 'The selling price is' : 'The MRP is');
        warnings.add(ProductSaveWarning(pack: name, message: '$what 0 or empty.'));
      }
    }

    final changed = saved == null ||
        !_sameAmount(saved.displayRate, price) ||
        !_sameAmount(saved.printedMrp, mrp);
    if (!changed || mrp <= 0) continue;

    if (price > 0 && mrp < price && !_sameAmount(mrp, price)) {
      warnings.add(ProductSaveWarning(
        pack: name,
        message: 'The MRP ${_rupees(mrp)} is below the selling price ${_rupees(price)}.',
      ));
    } else if (price > 0 && mrp > price * kMaxMrpToPriceRatio) {
      warnings.add(ProductSaveWarning(
        pack: name,
        message: 'The MRP ${_rupees(mrp)} is ${(mrp / price).toStringAsFixed(1)} times '
            'the selling price ${_rupees(price)}.',
      ));
    }

    final other = _mostDifferentPack(packs, i);
    if (other != null && reportedPairs.add(i < other ? '$i-$other' : '$other-$i')) {
      warnings.add(ProductSaveWarning(
        pack: name,
        message: 'The MRP comes to ${_rupees(_mrpPerPiece(pack))} per piece, but '
            '${_rupees(_mrpPerPiece(packs[other]))} per piece in '
            '"${_packName(packs[other], other)}", which has the same size.',
      ));
    }
  }
  return warnings;
}

/// True for names such as "Buy 1 Get 1", "BOGO", "20% off" or "Spray Pump Free", but not for
/// "Chlorine-Free" or "Free Flowing", which describe the product.
bool nameHasOffer(String name) {
  final text = name.toLowerCase().replaceAll(RegExp(r'[‐‑‒–—]'), '-');
  if (_offer.hasMatch(text)) return true;
  return _free.allMatches(text).any((m) {
    final before = text.substring(0, m.start);
    final after = text.substring(m.end);
    return !_freeFromBefore.hasMatch(before) && !_freeDescribes.hasMatch(after);
  });
}

const String _count = r'(?:\d+|one|two|three|four|five)';
final RegExp _offer = RegExp(
  '\\bbuy\\s*$_count\\s*(?:,|\\+|&|and)?\\s*get\\s*$_count\\b'
  r'|\bb\d+g\d+\b|\bbogo\b|%\s*off\b',
);
final RegExp _free = RegExp(r'\bfree\b');

/// "chlorine-free", and the same words written with a space.
final RegExp _freeFromBefore = RegExp(
  r'-\s*$|\b(?:chlorine|chloride|silicon|silicone|residue|chemical|chemicals|sulphate|sulfate|'
  r'sodium|salt|toxin|virus|disease|pest|weed|dust|alcohol|solvent|odou?r|metal|metals|gmo)\s+$',
);

/// "free flowing powder", "free amino acids", "free from chlorine".
final RegExp _freeDescribes = RegExp(r'^[\s-]*(?:flowing|flow|living|amino|from|of|acid|acids)\b');

ProductVariant? _savedPack(Product? original, ProductVariant pack) {
  for (final v in original?.variants ?? const <ProductVariant>[]) {
    if (pack.id.isNotEmpty ? v.id == pack.id : (pack.sku.isNotEmpty && v.sku == pack.sku)) return v;
  }
  return null;
}

/// Index of the pack of the same size whose MRP per piece differs most, if by too much.
int? _mostDifferentPack(List<ProductVariant> packs, int index) {
  final size = _pieceSize(packs[index]);
  if (size == null) return null;
  final own = _mrpPerPiece(packs[index]);
  int? worst;
  var worstRatio = kMaxPerPieceMrpRatio;
  for (var i = 0; i < packs.length; i++) {
    if (i == index || packs[i].printedMrp <= 0 || _pieceSize(packs[i]) != size) continue;
    final other = _mrpPerPiece(packs[i]);
    final ratio = own > other ? own / other : other / own;
    if (ratio > worstRatio + 1e-9) {
      worst = i;
      worstRatio = ratio;
    }
  }
  return worst;
}

double _mrpPerPiece(ProductVariant v) => v.printedMrp / (v.packQuantity > 0 ? v.packQuantity : 1);

/// Size of one bottle or packet in g or ml, so that 1 kg equals 1000 g.
String? _pieceSize(ProductVariant v) {
  if (v.packSize <= 0) return null;
  final unit = v.unit.trim().toLowerCase();
  if (const {'kg', 'kgs', 'kilogram'}.contains(unit)) return '${v.packSize * 1000} g';
  if (const {'g', 'gm', 'gms', 'gram', 'grams'}.contains(unit)) return '${v.packSize} g';
  if (const {'l', 'lt', 'ltr', 'litre', 'liter'}.contains(unit)) return '${v.packSize * 1000} ml';
  return '${v.packSize} $unit';
}

String _packName(ProductVariant v, int index) =>
    v.label.trim().isNotEmpty ? v.label.trim() : 'Pack ${index + 1}';

bool _sameAmount(double a, double b) => (a - b).abs() < 0.005;

String _rupees(double n) => '₹${n.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')}';
