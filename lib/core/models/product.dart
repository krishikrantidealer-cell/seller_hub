import 'package:equatable/equatable.dart';

import 'product_seo.dart';

export 'product_seo.dart';

/// Dimensions model supporting both structured MongoDB Object & formatted text
class ProductDimensions extends Equatable {
  final double length;
  final double width;
  final double height;
  final String unit;

  const ProductDimensions({
    this.length = 0.0,
    this.width = 0.0,
    this.height = 0.0,
    this.unit = 'cm',
  });

  factory ProductDimensions.fromJson(dynamic json) {
    if (json == null) return const ProductDimensions();
    if (json is List) {
      if (json.isEmpty) return const ProductDimensions();
      return ProductDimensions.fromJson(json.first);
    }
    if (json is Map) {
      final map = Map<String, dynamic>.from(json);
      return ProductDimensions(
        length: _parseDouble(map['length']),
        width: _parseDouble(map['width']),
        height: _parseDouble(map['height']),
        unit: map['unit']?.toString() ?? 'cm',
      );
    } else if (json is String && json.isNotEmpty) {
      final parts = json.split(RegExp(r'[xX*]')).map((s) => s.trim()).toList();
      if (parts.length >= 3) {
        return ProductDimensions(
          length: _parseDouble(parts[0]),
          width: _parseDouble(parts[1]),
          height: _parseDouble(parts[2]),
          unit: json.contains('mm') ? 'mm' : (json.contains('m') ? 'm' : 'cm'),
        );
      }
    }
    return const ProductDimensions();
  }

  Map<String, dynamic> toJson() => {
    'length': length,
    'width': width,
    'height': height,
    'unit': unit,
  };

  String get formatted => '${length.toStringAsFixed(0)} x ${width.toStringAsFixed(0)} x ${height.toStringAsFixed(0)} $unit';

  @override
  List<Object?> get props => [length, width, height, unit];
}

/// Media Image representation matching backend Cloud Storage URLs
class ProductImage extends Equatable {
  final String id;
  final int displayOrder;
  final String midUrl;
  final String lowUrl;
  final String originalUrl;
  final String originalObjectName;
  final String midObjectName;
  final String lowObjectName;

  const ProductImage({
    this.id = '',
    this.displayOrder = 0,
    this.midUrl = '',
    this.lowUrl = '',
    this.originalUrl = '',
    this.originalObjectName = '',
    this.midObjectName = '',
    this.lowObjectName = '',
  });

  static const String defaultGcsBucketBase = 'https://storage.googleapis.com/sellerhub-prod-media-us';

  /// Determines whether a signed Google Cloud Storage URL has expired.
  static bool isUrlExpired(String? url) {
    if (url == null || url.isEmpty) return false;
    if (!url.contains('X-Goog-Date=') || !url.contains('X-Goog-Expires=')) return false;
    try {
      final uri = Uri.parse(url);
      final dateStr = uri.queryParameters['X-Goog-Date'];
      final expiresStr = uri.queryParameters['X-Goog-Expires'];
      if (dateStr == null || expiresStr == null || dateStr.length < 15) return false;
      final expiresSec = int.tryParse(expiresStr) ?? 900;
      final year = int.parse(dateStr.substring(0, 4));
      final month = int.parse(dateStr.substring(4, 6));
      final day = int.parse(dateStr.substring(6, 8));
      final hour = int.parse(dateStr.substring(9, 11));
      final min = int.parse(dateStr.substring(11, 13));
      final sec = int.parse(dateStr.substring(13, 15));
      final signedUtc = DateTime.utc(year, month, day, hour, min, sec);
      // 60-second grace window before hard expiration
      final expireUtc = signedUtc.add(Duration(seconds: expiresSec - 60));
      return DateTime.now().toUtc().isAfter(expireUtc);
    } catch (_) {
      return false;
    }
  }

  /// Whether any signed asset in this ProductImage is expired
  bool get isExpired {
    final candidate = midUrl.isNotEmpty ? midUrl : lowUrl;
    return isUrlExpired(candidate);
  }

  factory ProductImage.fromJson(Map<String, dynamic> json) {
    final id = _parseString(json['id'] ?? json['_id']);
    final displayOrder = _parseInt(json['displayOrder'] ?? json['DisplayOrder'], 0);

    final originalObj = _parseString(json['originalObjectName'] ?? json['OriginalObjectName']);
    final midObj = _parseString(json['midObjectName'] ?? json['MidObjectName']);
    final lowObj = _parseString(json['lowObjectName'] ?? json['LowObjectName']);

    String mid = _parseString(json['midUrl'] ?? json['MidUrl']);
    String low = _parseString(json['lowUrl'] ?? json['LowUrl']);
    String original = _parseString(json['originalUrl'] ?? json['OriginalUrl']);

    // If signed URLs are not present, synthesize from GCS object name paths
    if (mid.isEmpty && midObj.isNotEmpty) {
      mid = midObj.startsWith('http') ? midObj : '$defaultGcsBucketBase/$midObj';
    }
    if (low.isEmpty && lowObj.isNotEmpty) {
      low = lowObj.startsWith('http') ? lowObj : '$defaultGcsBucketBase/$lowObj';
    }
    if (original.isEmpty && originalObj.isNotEmpty) {
      original = originalObj.startsWith('http') ? originalObj : '$defaultGcsBucketBase/$originalObj';
    }

    // Fallbacks
    if (mid.isEmpty && low.isNotEmpty) mid = low;
    if (low.isEmpty && mid.isNotEmpty) low = mid;
    if (original.isEmpty && mid.isNotEmpty) original = mid;
    if (original.isEmpty && low.isNotEmpty) original = low;
    if (mid.isEmpty && original.isNotEmpty) mid = original;

    return ProductImage(
      id: id,
      displayOrder: displayOrder,
      midUrl: mid,
      lowUrl: low,
      originalUrl: original,
      originalObjectName: originalObj,
      midObjectName: midObj,
      lowObjectName: lowObj,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    '_id': id,
    'displayOrder': displayOrder,
    'midUrl': midUrl,
    'lowUrl': lowUrl,
    if (originalUrl.isNotEmpty) 'originalUrl': originalUrl,
    if (originalObjectName.isNotEmpty) 'originalObjectName': originalObjectName,
    if (midObjectName.isNotEmpty) 'midObjectName': midObjectName,
    if (lowObjectName.isNotEmpty) 'lowObjectName': lowObjectName,
  };

  @override
  List<Object?> get props => [
    id,
    displayOrder,
    midUrl,
    lowUrl,
    originalUrl,
    originalObjectName,
    midObjectName,
    lowObjectName,
  ];
}

/// Variant model encapsulating commercial, pricing, packaging & inventory specs
const List<String> kShippingThroughOptions = [
  'Shipping through Courier',
  'Shipping through Transport',
];

const List<String> kPaymentMethodOptions = [
  'PREPAID',
  'PARTIAL',
  'BOTH',
];

class ProductVariant extends Equatable {
  final String id;
  final String sku;
  final int displayOrder;
  final bool isDefault;
  final String label;
  final String unit;
  final int packSize;
  final int packQuantity;
  final String packUnit;
  final String shippedBy;
  final String shippingThrough;
  final double swg;
  final double productWeight;
  final String productWeightUnit;
  final int totalBaseQuantity;
  final String totalBaseUnit;
  final ProductDimensions dimensions;
  final double displayRate;
  final double printedMrp;
  final double courierCharges;
  final double codCharge;
  final String paymentMethod;
  final double discountRs;
  final double gstPercentage;
  final double commissionPercentage;
  final double discountPercentage;
  final int stock;
  final double pricePerBaseUnit;

  const ProductVariant({
    this.id = '',
    this.sku = '',
    this.displayOrder = 1,
    this.isDefault = true,
    this.label = '',
    this.unit = 'ml',
    this.packSize = 1,
    this.packQuantity = 1,
    this.packUnit = 'bottle',
    this.shippedBy = 'essentialbiocropscience',
    this.shippingThrough = '',
    this.swg = 0.0,
    this.productWeight = 0.0,
    this.productWeightUnit = 'g',
    this.totalBaseQuantity = 1,
    this.totalBaseUnit = 'ml',
    this.dimensions = const ProductDimensions(),
    this.displayRate = 0.0,
    this.printedMrp = 0.0,
    this.courierCharges = 0.0,
    this.codCharge = 60.0,
    this.paymentMethod = '',
    this.discountRs = 0.0,
    this.gstPercentage = 18.0,
    this.commissionPercentage = 0.0,
    this.discountPercentage = 0.0,
    this.stock = 0,
    this.pricePerBaseUnit = 0.0,
  });

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    final disp = _parseDouble(json['displayRate'] ?? json['Display Rate']);
    final mrp = _parseDouble(json['printedMrp'] ?? json['Printed MRP']);
    double disc = _parseDouble(json['discountRs'] ?? json['DiscountRS']);
    if (disc <= 0.0 && mrp > disp) {
      disc = mrp - disp;
    }
    double discPct = _parseDouble(json['discountPercentage'] ?? json['Discount Percentage']);
    if (discPct <= 0.0 && mrp > 0 && disc > 0) {
      discPct = (disc / mrp * 100);
    }
    final totalBaseQty = _parseInt(json['totalBaseQuantity'], 1000);
    double pricePerBaseUnit = _parseDouble(json['pricePerBaseUnit']);
    if (pricePerBaseUnit <= 0.0 && totalBaseQty > 0 && disp > 0) {
      pricePerBaseUnit = disp / totalBaseQty;
    }

    return ProductVariant(
      id: _parseString(json['_id'] ?? json['id']),
      sku: _parseString(json['sku'] ?? json['SKU']),
      displayOrder: _parseInt(json['displayOrder'], 1),
      isDefault: json['isDefault'] == true,
      label: _parseString(json['label'] ?? json['Varient'] ?? json['variant']),
      unit: _parseString(json['unit'] ?? json['Unit'] ?? json['packSizeUnit'] ?? 'ml'),
      packSize: _parseInt(json['packSize'] ?? json['Pack Size'], 1),
      packQuantity: _parseInt(json['packQuantity'], 1),
      packUnit: _parseString(json['packUnit'] ?? 'bottle'),
      shippedBy: _parseString(json['shippedBy'] ?? json['Shipped By'] ?? 'essentialbiocropscience'),
      shippingThrough: _parseString(json['shippingThrough'] ?? ''),
      swg: _parseDouble(json['swg'] ?? json['SWG']),
      productWeight: _parseDouble(json['productWeight'] ?? json['weight']),
      productWeightUnit: _parseString(json['productWeightUnit'] ?? 'g'),
      totalBaseQuantity: totalBaseQty,
      totalBaseUnit: _parseString(json['totalBaseUnit'] ?? 'ml'),
      dimensions: ProductDimensions.fromJson(json['dimensions'] ?? json['Dimmensions']),
      displayRate: disp,
      printedMrp: mrp,
      courierCharges: _parseDouble(json['courierCharges'] ?? json['Courier Charges']),
      codCharge: _parseDouble(json['codCharge'] ?? json['COD Charge'] ?? 60.0, 60.0),
      paymentMethod: _parseString(json['paymentMethod'] ?? '').toUpperCase(),
      discountRs: disc,
      gstPercentage: _parseDouble(json['gstPercentage'] ?? json['gst'] ?? json['GST'] ?? 5.0, 5.0),
      commissionPercentage: _parseDouble(json['commissionPercentage'] ?? json['Commission Percentage']),
      discountPercentage: discPct,
      stock: _parseInt(json['stock'] ?? json['Stock']),
      pricePerBaseUnit: pricePerBaseUnit,
    );
  }

  Map<String, dynamic> toJson() => {
    '_id': id,
    'id': id,
    'sku': sku,
    'displayOrder': displayOrder,
    'isDefault': isDefault,
    'label': label,
    'unit': unit,
    'packSize': packSize,
    'packQuantity': packQuantity,
    'packUnit': packUnit,
    'shippedBy': shippedBy,
    'shippingThrough': shippingThrough,
    'swg': swg,
    'productWeight': productWeight,
    'productWeightUnit': productWeightUnit,
    'totalBaseQuantity': totalBaseQuantity,
    'totalBaseUnit': totalBaseUnit,
    'dimensions': dimensions.toJson(),
    'displayRate': displayRate,
    'printedMrp': printedMrp,
    'courierCharges': courierCharges,
    'codCharge': codCharge,
    'paymentMethod': paymentMethod,
    'discountRs': discountRs,
    'gstPercentage': gstPercentage,
    'commissionPercentage': commissionPercentage,
    'discountPercentage': discountPercentage,
    'stock': stock,
    'pricePerBaseUnit': pricePerBaseUnit,
  };

  Map<String, dynamic> toAdminPayload() {
    final effectiveDisplayRate = displayRate >= 0 ? displayRate : 0.0;
    final effectiveMrp = (printedMrp >= effectiveDisplayRate && printedMrp > 0)
        ? printedMrp
        : (effectiveDisplayRate > 0 ? effectiveDisplayRate : 0.0);

    return {
      if (id.isNotEmpty && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(id)) 'id': id,
      if (sku.isNotEmpty) 'sku': sku,
      if (displayOrder > 0) 'displayOrder': displayOrder,
      'isDefault': isDefault,
      'label': label.isNotEmpty ? label : '500 ml Bottle',
      'unit': unit.isNotEmpty ? unit : 'ml',
      'packSize': packSize > 0 ? packSize : 500,
      'packQuantity': packQuantity > 0 ? packQuantity : 1,
      'shippedBy': shippedBy.isNotEmpty ? shippedBy : 'essentialbiocropscience',
      if (shippingThrough.isNotEmpty) 'shippingThrough': shippingThrough,
      'displayRate': effectiveDisplayRate,
      'printedMrp': effectiveMrp,
      if (courierCharges > 0) 'courierCharges': courierCharges,
      'codCharge': codCharge >= 0 ? codCharge : 0.0,
      if (paymentMethod.isNotEmpty) 'paymentMethod': paymentMethod,
      'discountRs': (effectiveMrp > effectiveDisplayRate) ? (effectiveMrp - effectiveDisplayRate) : 0.0,
      'gstPercentage': gstPercentage >= 0 ? gstPercentage : 5.0,
      'commissionPercentage': commissionPercentage >= 0 ? commissionPercentage : 0.0,
      'discountPercentage': effectiveMrp > 0 ? ((effectiveMrp - effectiveDisplayRate) / effectiveMrp * 100) : 0.0,
      'stock': stock >= 0 ? stock : 0,
      if (swg > 0) 'swg': swg,
      if (productWeight > 0) 'productWeight': productWeight,
      if (productWeight > 0) 'productWeightUnit': productWeightUnit.isNotEmpty ? productWeightUnit : 'g',
      'dimensions': [
        {
          'length': dimensions.length > 0 ? dimensions.length : 20.0,
          'width': dimensions.width > 0 ? dimensions.width : 10.0,
          'height': dimensions.height > 0 ? dimensions.height : 10.0,
          'unit': dimensions.unit.isNotEmpty ? dimensions.unit : 'cm',
        },
      ],
    };
  }

  ProductVariant copyWith({
    String? id,
    String? sku,
    int? displayOrder,
    bool? isDefault,
    String? label,
    String? unit,
    int? packSize,
    int? packQuantity,
    String? packUnit,
    String? shippedBy,
    String? shippingThrough,
    double? swg,
    double? productWeight,
    String? productWeightUnit,
    int? totalBaseQuantity,
    String? totalBaseUnit,
    ProductDimensions? dimensions,
    double? displayRate,
    double? printedMrp,
    double? courierCharges,
    double? codCharge,
    String? paymentMethod,
    double? discountRs,
    double? gstPercentage,
    double? commissionPercentage,
    double? discountPercentage,
    int? stock,
    double? pricePerBaseUnit,
  }) {
    return ProductVariant(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      displayOrder: displayOrder ?? this.displayOrder,
      isDefault: isDefault ?? this.isDefault,
      label: label ?? this.label,
      unit: unit ?? this.unit,
      packSize: packSize ?? this.packSize,
      packQuantity: packQuantity ?? this.packQuantity,
      packUnit: packUnit ?? this.packUnit,
      shippedBy: shippedBy ?? this.shippedBy,
      shippingThrough: shippingThrough ?? this.shippingThrough,
      swg: swg ?? this.swg,
      productWeight: productWeight ?? this.productWeight,
      productWeightUnit: productWeightUnit ?? this.productWeightUnit,
      totalBaseQuantity: totalBaseQuantity ?? this.totalBaseQuantity,
      totalBaseUnit: totalBaseUnit ?? this.totalBaseUnit,
      dimensions: dimensions ?? this.dimensions,
      displayRate: displayRate ?? this.displayRate,
      printedMrp: printedMrp ?? this.printedMrp,
      courierCharges: courierCharges ?? this.courierCharges,
      codCharge: codCharge ?? this.codCharge,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      discountRs: discountRs ?? this.discountRs,
      gstPercentage: gstPercentage ?? this.gstPercentage,
      commissionPercentage: commissionPercentage ?? this.commissionPercentage,
      discountPercentage: discountPercentage ?? this.discountPercentage,
      stock: stock ?? this.stock,
      pricePerBaseUnit: pricePerBaseUnit ?? this.pricePerBaseUnit,
    );
  }

  @override
  List<Object?> get props => [
    id,
    sku,
    displayOrder,
    isDefault,
    label,
    packSize,
    displayRate,
    printedMrp,
    courierCharges,
    shippingThrough,
    codCharge,
    paymentMethod,
    gstPercentage,
    swg,
    productWeight,
    productWeightUnit,
    stock,
    pricePerBaseUnit,
  ];
}

/// Enterprise Agri-Commerce Product Model compatible with MongoDB BSON and Flat 38-Field Schema
class Product extends Equatable {
  final String id;
  final String sku;
  final String productCode;
  final String hsnCode;
  final String sellerId;
  final String title;
  final String brandName;
  final String technicalName;
  final String vendor;
  final String sellerName;
  final String description;
  final List<String> images;
  final List<ProductImage> productImages;
  final String technicalContent;
  final List<String> featuresList;
  final List<String> benefitsList;
  final String modeOfAction;
  final List<String> suitableCropsList;
  final List<String> targetPestsList;
  final List<String> targetDiseasesList;
  final String dosage;
  final String applicationMethod;
  final String category;
  final String categoryId;
  final List<String> subCategoryIds;
  final String collections;
  final List<String> collectionIds;
  final String subCollections;
  final List<String> subCollectionIds;
  final List<String> assignedCollections;
  final bool isAvailable;
  final bool isFeatured;
  final int displayOrder;
  final Map<String, int> categorySortOrders;
  final Map<String, int> collectionSortOrders;
  final bool isMarketplace;
  final List<ProductVariant> variants;
  final double ratings;
  final int totalReviews;
  final String refundPolicy;
  final double productWeight;
  final String productWeightUnit;
  final ProductDimensions productDimensions;
  final String status;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int version;

  /// Search engine listing; null when the backend did not send one (never overwritten then).
  final ProductSeo? seo;

  // Fallback flat fields for direct access
  final String _flatVariant;
  final String _flatPackSize;
  final double _flatDisplayRate;
  final double _flatPrintedMrp;
  final double _flatDiscountRs;
  final String _flatUnit;
  final double _flatGst;
  final double _flatDiscountPercentage;
  final String _flatShippedBy;
  final String _flatSwg;
  final int _flatStock;
  final String _flatDimensions;

  Product({
    this.id = '',
    this.sku = '',
    this.productCode = '',
    this.hsnCode = '3808',
    this.sellerId = '',
    required this.title,
    this.brandName = '',
    this.technicalName = '',
    String vendor = '',
    String sellerName = '',
    this.description = '',
    this.images = const [],
    this.productImages = const [],
    this.technicalContent = '',
    String features = '',
    List<String>? featuresList,
    String benefits = '',
    List<String>? benefitsList,
    this.modeOfAction = '',
    String suitableCrop = '',
    List<String>? suitableCropsList,
    String targetPests = '',
    List<String>? targetPestsList,
    String targetDiseases = '',
    List<String>? targetDiseasesList,
    this.dosage = '',
    this.applicationMethod = '',
    this.category = '',
    this.categoryId = '',
    this.subCategoryIds = const [],
    this.collections = '',
    this.collectionIds = const [],
    this.subCollections = '',
    this.subCollectionIds = const [],
    this.assignedCollections = const [],
    this.isAvailable = false,
    this.isFeatured = false,
    this.displayOrder = 999999,
    this.categorySortOrders = const {},
    this.collectionSortOrders = const {},
    this.isMarketplace = true,
    this.variants = const [],
    this.ratings = 0.0,
    this.totalReviews = 0,
    this.refundPolicy = '',
    this.productWeight = 0.0,
    this.productWeightUnit = 'g',
    this.productDimensions = const ProductDimensions(),
    this.status = 'ACTIVE',
    this.isDeleted = false,
    this.deletedAt,
    this.createdAt,
    this.updatedAt,
    this.version = 1,
    this.seo,
    // Flat field properties
    String variant = '',
    String packSize = '',
    double displayRate = 0.0,
    double printedMrp = 0.0,
    double discountRs = 0.0,
    String unit = '',
    double gst = 18.0,
    double discountPercentage = 0.0,
    String shippedBy = 'essentialbiocropscience',
    String swg = '',
    int stock = 0,
    String dimensions = '',
  })  : vendor = vendor.isNotEmpty ? vendor : sellerName,
        sellerName = sellerName.isNotEmpty ? sellerName : vendor,
        featuresList = featuresList ?? (features.isNotEmpty ? [features] : const []),
        benefitsList = benefitsList ?? (benefits.isNotEmpty ? [benefits] : const []),
        suitableCropsList = suitableCropsList ?? (suitableCrop.isNotEmpty ? [suitableCrop] : const []),
        targetPestsList = targetPestsList ?? (targetPests.isNotEmpty ? [targetPests] : const []),
        targetDiseasesList = targetDiseasesList ?? (targetDiseases.isNotEmpty ? [targetDiseases] : const []),
        _flatVariant = variant,
        _flatPackSize = packSize,
        _flatDisplayRate = displayRate,
        _flatPrintedMrp = printedMrp,
        _flatDiscountRs = discountRs,
        _flatUnit = unit,
        _flatGst = gst,
        _flatDiscountPercentage = discountPercentage,
        _flatShippedBy = shippedBy,
        _flatSwg = swg,
        _flatStock = stock,
        _flatDimensions = dimensions;

  // Active / Default Variant resolution
  ProductVariant? get defaultVariant {
    if (variants.isEmpty) return null;
    return variants.firstWhere((v) => v.isDefault, orElse: () => variants.first);
  }

  int get variantsCount => variants.isNotEmpty ? variants.length : 1;
  bool get hasMultipleVariants => variants.length > 1;
  double get averageRating => ratings;

  double get minDisplayRate {
    if (variants.isEmpty) return displayRate;
    return variants.map((v) => v.displayRate).reduce((a, b) => a < b ? a : b);
  }

  double get maxDisplayRate {
    if (variants.isEmpty) return displayRate;
    return variants.map((v) => v.displayRate).reduce((a, b) => a > b ? a : b);
  }

  double get minMrp {
    if (variants.isEmpty) return printedMrp;
    return variants.map((v) => v.printedMrp).reduce((a, b) => a < b ? a : b);
  }

  double get maxMrp {
    if (variants.isEmpty) return printedMrp;
    return variants.map((v) => v.printedMrp).reduce((a, b) => a > b ? a : b);
  }

  int get totalStock {
    if (variants.isEmpty) return stock;
    return variants.fold(0, (sum, v) => sum + v.stock);
  }

  String get priceRangeFormatted {
    if (variants.isEmpty) return '₹${displayRate.toStringAsFixed(0)}';
    if (minDisplayRate == maxDisplayRate) return '₹${minDisplayRate.toStringAsFixed(0)}';
    return '₹${minDisplayRate.toStringAsFixed(0)} - ₹${maxDisplayRate.toStringAsFixed(0)}';
  }

  String get mrpRangeFormatted {
    if (variants.isEmpty) return '₹${printedMrp.toStringAsFixed(0)}';
    if (minMrp == maxMrp) return '₹${minMrp.toStringAsFixed(0)}';
    return '₹${minMrp.toStringAsFixed(0)} - ₹${maxMrp.toStringAsFixed(0)}';
  }

  String get resolvedCategory {
    if (category.isNotEmpty && category.trim().isNotEmpty) return category;
    final t = '$title $description'.toLowerCase();
    if (t.contains('insecticide') || t.contains('insect')) return 'Insecticides';
    if (t.contains('fungicide') || t.contains('fungi')) return 'Fungicides';
    if (t.contains('bio fertilizer') || t.contains('fertilizer') || t.contains('fertiliser')) return 'Fertilizers';
    if (t.contains('bio pesticide') || t.contains('pesticide')) return 'Bio Pesticides';
    if (t.contains('herbicide') || t.contains('weedicide')) return 'Herbicides';
    if (t.contains('seed')) return 'Seeds';
    if (t.contains('stimulant') || t.contains('growth')) return 'Bio Stimulants';
    return 'Agri Inputs';
  }

  String get image => thumbnailUrl;
  double get price => displayRate;

  /// Returns true if any image associated with this product is expired
  bool get hasExpiredImages {
    if (productImages.isEmpty) return false;
    return productImages.any((img) => img.isExpired);
  }

  /// All valid candidate image URLs in order of preference
  List<String> get candidateImageUrls {
    final list = <String>[];
    for (final img in productImages) {
      if (!img.isExpired) {
        if (img.midUrl.isNotEmpty && !list.contains(img.midUrl)) list.add(img.midUrl);
        if (img.lowUrl.isNotEmpty && !list.contains(img.lowUrl)) list.add(img.lowUrl);
        if (img.originalUrl.isNotEmpty && !list.contains(img.originalUrl)) list.add(img.originalUrl);
      }
    }
    for (final img in images) {
      if (!ProductImage.isUrlExpired(img) && !list.contains(img)) list.add(img);
    }
    // Fallback if all were flagged expired
    if (list.isEmpty) {
      for (final img in productImages) {
        if (img.midUrl.isNotEmpty && !list.contains(img.midUrl)) list.add(img.midUrl);
        if (img.lowUrl.isNotEmpty && !list.contains(img.lowUrl)) list.add(img.lowUrl);
      }
      for (final img in images) {
        if (!list.contains(img)) list.add(img);
      }
    }
    return list;
  }

  String get thumbnailUrl {
    if (productImages.isNotEmpty) {
      // Prioritize non-expired images
      for (final img in productImages) {
        if (!img.isExpired) {
          if (img.lowUrl.isNotEmpty) return img.lowUrl;
          if (img.midUrl.isNotEmpty) return img.midUrl;
          if (img.originalUrl.isNotEmpty) return img.originalUrl;
        }
      }
      final first = productImages.first;
      if (first.lowUrl.isNotEmpty) return first.lowUrl;
      if (first.midUrl.isNotEmpty) return first.midUrl;
      if (first.originalUrl.isNotEmpty) return first.originalUrl;
    }
    if (images.isNotEmpty) {
      for (final img in images) {
        if (!ProductImage.isUrlExpired(img)) return img;
      }
      return images.first;
    }
    return '';
  }

  String get primaryImageUrl {
    if (productImages.isNotEmpty) {
      for (final img in productImages) {
        if (!img.isExpired) {
          if (img.midUrl.isNotEmpty) return img.midUrl;
          if (img.lowUrl.isNotEmpty) return img.lowUrl;
          if (img.originalUrl.isNotEmpty) return img.originalUrl;
        }
      }
      final first = productImages.first;
      if (first.midUrl.isNotEmpty) return first.midUrl;
      if (first.lowUrl.isNotEmpty) return first.lowUrl;
      if (first.originalUrl.isNotEmpty) return first.originalUrl;
    }
    if (images.isNotEmpty) {
      for (final img in images) {
        if (!ProductImage.isUrlExpired(img)) return img;
      }
      return images.first;
    }
    return '';
  }

  String get originalImageUrl {
    if (productImages.isNotEmpty) {
      for (final img in productImages) {
        if (!img.isExpired) {
          if (img.originalUrl.isNotEmpty &&
              (img.originalUrl.contains('X-Goog-Signature') ||
                  img.originalUrl.contains('token') ||
                  !img.originalUrl.contains('storage.googleapis.com'))) {
            return img.originalUrl;
          }
          if (img.midUrl.isNotEmpty) return img.midUrl;
          if (img.originalUrl.isNotEmpty) return img.originalUrl;
          if (img.lowUrl.isNotEmpty) return img.lowUrl;
        }
      }
      final first = productImages.first;
      if (first.midUrl.isNotEmpty) return first.midUrl;
      if (first.originalUrl.isNotEmpty) return first.originalUrl;
      if (first.lowUrl.isNotEmpty) return first.lowUrl;
    }
    if (images.isNotEmpty) {
      for (final img in images) {
        if (!ProductImage.isUrlExpired(img)) return img;
      }
      return images.first;
    }
    return '';
  }

  String get highResImageUrl {
    if (productImages.isNotEmpty) {
      for (final img in productImages) {
        if (!img.isExpired) {
          if (img.midUrl.isNotEmpty) return img.midUrl;
          if (img.originalUrl.isNotEmpty) return img.originalUrl;
          if (img.lowUrl.isNotEmpty) return img.lowUrl;
        }
      }
      final first = productImages.first;
      if (first.midUrl.isNotEmpty) return first.midUrl;
      if (first.originalUrl.isNotEmpty) return first.originalUrl;
      if (first.lowUrl.isNotEmpty) return first.lowUrl;
    }
    if (images.isNotEmpty) {
      for (final img in images) {
        if (!ProductImage.isUrlExpired(img)) return img;
      }
      return images.first;
    }
    return '';
  }

  // Convenience Properties mapping all 38 official schema attributes
  String get features => featuresList.join(', ');
  String get benefits => benefitsList.join(', ');
  String get suitableCrop => suitableCropsList.join(', ');
  String get targetPests => targetPestsList.join(', ');
  String get targetDiseases => targetDiseasesList.join(', ');

  String get variant => defaultVariant?.label.isNotEmpty == true ? defaultVariant!.label : _flatVariant;
  String get packSize => defaultVariant != null ? defaultVariant!.packSize.toString() : _flatPackSize;
  String get unit => defaultVariant?.unit.isNotEmpty == true ? defaultVariant!.unit : _flatUnit;
  double get displayRate => defaultVariant != null ? defaultVariant!.displayRate : _flatDisplayRate;
  double get printedMrp => defaultVariant != null ? defaultVariant!.printedMrp : _flatPrintedMrp;
  double get discountRs => defaultVariant != null ? defaultVariant!.discountRs : _flatDiscountRs;
  double get gst => _flatGst > 0 ? _flatGst : (defaultVariant?.gstPercentage ?? 0.0);
  double get discountPercentage => defaultVariant != null ? defaultVariant!.discountPercentage : _flatDiscountPercentage;
  int get stock => defaultVariant != null ? defaultVariant!.stock : _flatStock;
  String get shippedBy => defaultVariant?.shippedBy.isNotEmpty == true ? defaultVariant!.shippedBy : _flatShippedBy;
  String get shippingThrough => defaultVariant?.shippingThrough ?? '';
  double get codCharge => defaultVariant != null ? defaultVariant!.codCharge : 60.0;
  String get paymentMethod => defaultVariant?.paymentMethod ?? '';
  String get swg => defaultVariant?.swg != null ? defaultVariant!.swg.toString() : _flatSwg;
  String get dimensions => defaultVariant?.dimensions.formatted.isNotEmpty == true
      ? defaultVariant!.dimensions.formatted
      : (productDimensions.formatted != '0 x 0 x 0 cm' ? productDimensions.formatted : _flatDimensions);

  factory Product.fromJson(Map<String, dynamic> json) {
    // Parse variants if present
    List<ProductVariant> parsedVariants = [];
    if (json['variants'] is List) {
      parsedVariants = (json['variants'] as List)
          .whereType<Map>()
          .map((v) => ProductVariant.fromJson(Map<String, dynamic>.from(v)))
          .toList();
      parsedVariants.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    }

    final id = _parseString(json['_id'] ?? json['id']);
    final sku = _parseString(json['sku'] ?? json['productCode'] ?? json['Product Code']);
    final productCode = _parseString(json['productCode'] ?? json['Product Code'] ?? json['sku']);
    final hsnCode = _parseString(json['hsnCode'] ?? json['HSN Code']);
    final sellerId = _parseString(json['sellerId'] ?? json['seller_id']);
    final title = _parseString(json['title'] ?? json['Title']);
    // A non-branded seller's product carries no brand, even if an older one is still stored.
    final brandName = json['nonBranded'] == true
        ? ''
        : _parseString(json['brandName'] ?? json['Brand Name'] ?? json['brand_name'] ?? json['brand'] ?? json['Brand']);
    final technicalName = _parseString(json['technicalName'] ?? json['Technical Name']);
    final rawSellerName = _parseString(json['sellerName'] ?? json['Seller Name'] ?? json['seller_name']);
    final rawVendor = _parseString(json['vendor'] ?? json['Vendor']);
    final effectiveSellerName = rawSellerName.isNotEmpty ? rawSellerName : rawVendor;
    final effectiveVendor = rawVendor.isNotEmpty ? rawVendor : effectiveSellerName;
    final description = _parseString(json['description'] ?? json['Description']);

    List<ProductImage> parsedProductImages = [];
    final rawImgs = json['productImages'] ?? json['ProductImages'];
    if (rawImgs is List) {
      parsedProductImages = rawImgs
          .whereType<Map>()
          .map((m) => ProductImage.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      parsedProductImages.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    }

    var images = _parseListString(json['images'] ?? json['Images']);
    if (images.isEmpty && parsedProductImages.isNotEmpty) {
      images = parsedProductImages
          .map((img) => img.midUrl.isNotEmpty ? img.midUrl : (img.lowUrl.isNotEmpty ? img.lowUrl : img.originalUrl))
          .where((url) => url.isNotEmpty)
          .toList();
    }

    final technicalContent = _parseString(json['technicalContent'] ?? json['Technical Content']);
    final featuresList = _parseListString(json['features'] ?? json['Features']);
    final benefitsList = _parseListString(json['benefits'] ?? json['Benefites']);
    final modeOfAction = _parseString(json['modeOfAction'] ?? json['Mode of Action']);
    final suitableCropsList = _parseListString(json['suitableCrops'] ?? json['Suitable Crop'] ?? json['suitableCrop']);
    final targetPestsList = _parseListString(json['targetPests'] ?? json['Target Pests']);
    final targetDiseasesList = _parseListString(json['targetDiseases'] ?? json['Target Diseases']);

    final dosage = _parseString(json['dosage'] ?? json['Dosage']);
    final applicationMethod = _parseString(json['applicationMethod'] ?? json['Application Method']);

    var categoryId = '';
    var category = '';
    if (json['category'] is Map) {
      final catMap = Map<String, dynamic>.from(json['category'] as Map);
      categoryId = _parseString(catMap['id'] ?? catMap['_id']);
      category = _parseString(catMap['name'] ?? catMap['title']);
    } else {
      category = _parseString(json['category'] ?? json['Category'] ?? json['categoryName']);
      categoryId = _parseString(json['categoryId'] ?? json['category_id']);
    }

    final subCategoryIds = _parseListString(json['subCategoryIds'] ?? json['sub_category_ids']);
    final collections = _parseString(json['collections'] ?? json['Collections']);
    var collectionIds = _parseListString(json['collectionIds'] ?? json['collection_ids']);
    final subCollections = _parseString(json['subCollections'] ?? json['Sub Collections']);
    final subCollectionIds = _parseListString(json['subCollectionIds'] ?? json['sub_collection_ids']);
    final assignedCollections = _parseListString(json['assignedCollections'] ?? json['assigned_collections']);
    if (collectionIds.isEmpty && assignedCollections.isNotEmpty) {
      collectionIds = List<String>.from(assignedCollections);
    }

    final isAvailable = json['isAvailable'] as bool? ?? json['Is_Available'] as bool? ?? true;
    final isFeatured = json['isFeatured'] as bool? ?? json['Is_featured'] as bool? ?? false;
    final displayOrder = _parseInt(json['displayOrder'], 999999);
    final categorySortOrders = _parseSortOrderMap(json['categorySortOrders']);
    final collectionSortOrders = _parseSortOrderMap(json['collectionSortOrders']);
    final isMarketplace = json['isMarketplace'] as bool? ?? true;

    final ratings = _parseDouble(json['averageRating'] ?? json['ratings'] ?? json['Ratings']);
    final totalReviews = _parseInt(json['totalReviews'] ?? json['Total Reviews'], 0);
    final refundPolicy = _parseString(json['refundPolicy'] ?? json['Refund Policy']);
    final productWeight = _parseDouble(json['productWeight'] ?? json['Product Weight']);
    final productWeightUnit = _parseString(json['productWeightUnit'] ?? json['Product Weight Unit'] ?? 'kg');
    final productDimensions = ProductDimensions.fromJson(json['dimensions'] ?? json['Dimmensions']);
    final status = _parseString(json['status'] ?? 'ACTIVE');
    final isDeleted = json['isDeleted'] as bool? ?? false;
    final version = _parseInt(json['version'], 1);

    DateTime? deletedAt;
    if (json['deletedAt'] != null) {
      deletedAt = DateTime.tryParse(_parseString(json['deletedAt']));
    }
    DateTime? createdAt;
    if (json['createdAt'] != null) {
      createdAt = DateTime.tryParse(_parseString(json['createdAt']));
    }
    DateTime? updatedAt;
    if (json['updatedAt'] != null) {
      updatedAt = DateTime.tryParse(_parseString(json['updatedAt']));
    }

    // Flat fallbacks if variants not provided
    var flatVariant = _parseString(json['variant'] ?? json['Varient']);
    var flatPackSize = _parseString(json['packSize'] ?? json['Pack Size']);
    var flatDisplayRate = _parseDouble(json['displayRate'] ?? json['Display Rate']);
    var flatPrintedMrp = _parseDouble(json['printedMrp'] ?? json['Printed MRP']);
    var flatDiscountRs = _parseDouble(json['discountRs'] ?? json['DiscountRS']);
    var flatUnit = _parseString(json['unit'] ?? json['Unit']);
    var flatGst = _parseDouble(json['gst'] ?? json['GST'] ?? 5.0, 5.0);
    var flatDiscountPct = _parseDouble(json['discountPercentage'] ?? json['Discount Percentage']);
    var flatShippedBy = _parseString(json['shippedBy'] ?? json['Shipped By'] ?? 'essentialbiocropscience');
    var flatSwg = _parseString(json['swg'] ?? json['SWG']);
    var flatStock = _parseInt(json['stock'] ?? json['Stock']);
    final flatDims = _parseString(json['dimensions'] ?? json['Dimmensions']);

    // If variants were parsed, populate the flat fields from the default variant
    if (parsedVariants.isNotEmpty) {
      final defaultVar = parsedVariants.firstWhere((v) => v.isDefault, orElse: () => parsedVariants.first);
      if (flatVariant.isEmpty) flatVariant = defaultVar.label;
      if (flatPackSize.isEmpty) flatPackSize = defaultVar.packSize.toString();
      if (flatDisplayRate <= 0.0) flatDisplayRate = defaultVar.displayRate;
      if (flatPrintedMrp <= 0.0) flatPrintedMrp = defaultVar.printedMrp;
      if (flatDiscountRs <= 0.0) flatDiscountRs = defaultVar.discountRs;
      if (flatUnit.isEmpty) flatUnit = defaultVar.unit;
      if (flatGst <= 0.0) flatGst = defaultVar.gstPercentage;
      if (flatDiscountPct <= 0.0) flatDiscountPct = defaultVar.discountPercentage;
      if (flatShippedBy == 'Seller') flatShippedBy = defaultVar.shippedBy;
      if (flatSwg.isEmpty && defaultVar.swg > 0) flatSwg = defaultVar.swg.toString();
      if (flatStock <= 0) flatStock = defaultVar.stock;
    }

    return Product(
      id: id,
      sku: sku,
      productCode: productCode,
      hsnCode: hsnCode,
      sellerId: sellerId,
      title: title,
      brandName: brandName,
      technicalName: technicalName,
      vendor: effectiveVendor,
      sellerName: effectiveSellerName,
      description: description,
      images: images,
      productImages: parsedProductImages,
      technicalContent: technicalContent,
      featuresList: featuresList,
      benefitsList: benefitsList,
      modeOfAction: modeOfAction,
      suitableCropsList: suitableCropsList,
      targetPestsList: targetPestsList,
      targetDiseasesList: targetDiseasesList,
      dosage: dosage,
      applicationMethod: applicationMethod,
      category: category,
      categoryId: categoryId,
      subCategoryIds: subCategoryIds,
      collections: collections,
      collectionIds: collectionIds,
      subCollections: subCollections,
      subCollectionIds: subCollectionIds,
      assignedCollections: assignedCollections.isNotEmpty
          ? assignedCollections
          : [...collectionIds, ...subCollectionIds],
      isAvailable: isAvailable,
      isFeatured: isFeatured,
      displayOrder: displayOrder,
      categorySortOrders: categorySortOrders,
      collectionSortOrders: collectionSortOrders,
      isMarketplace: isMarketplace,
      variants: parsedVariants,
      ratings: ratings,
      totalReviews: totalReviews,
      refundPolicy: refundPolicy,
      productWeight: productWeight,
      productWeightUnit: productWeightUnit,
      productDimensions: productDimensions,
      status: status,
      isDeleted: isDeleted,
      deletedAt: deletedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
      version: version,
      seo: ProductSeo.fromJsonOrNull(json['seo']),
      // Flat values
      variant: flatVariant,
      packSize: flatPackSize,
      displayRate: flatDisplayRate,
      printedMrp: flatPrintedMrp,
      discountRs: flatDiscountRs,
      unit: flatUnit,
      gst: flatGst,
      discountPercentage: flatDiscountPct,
      shippedBy: flatShippedBy,
      swg: flatSwg,
      stock: flatStock,
      dimensions: flatDims,
    );
  }

  /// Exports in exact MongoDB production document structure
  Map<String, dynamic> toMongoJson() => {
    if (id.isNotEmpty) '_id': id,
    'sku': sku.isNotEmpty ? sku : productCode,
    'productCode': productCode,
    'hsnCode': hsnCode,
    if (sellerId.isNotEmpty && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(sellerId))
      'sellerId': sellerId,
    'title': title,
    'brandName': brandName,
    'technicalName': technicalName,
    'vendor': vendor,
    'sellerName': sellerName,
    'description': description,
    'images': images,
    'productImages': productImages.map((p) => p.toJson()).toList(),
    'technicalContent': technicalContent,
    'features': featuresList,
    'benefits': benefitsList,
    'modeOfAction': modeOfAction,
    'suitableCrops': suitableCropsList,
    'targetPests': targetPestsList,
    'targetDiseases': targetDiseasesList,
    'dosage': dosage,
    'applicationMethod': applicationMethod,
    'categoryId': categoryId,
    'collectionIds': collectionIds,
    'subCollectionIds': subCollectionIds,
    'assignedCollections': assignedCollections,
    'dimensions': productDimensions.toJson(),
    'isAvailable': isAvailable,
    'isFeatured': isFeatured,
    'isMarketplace': isMarketplace,
    'variants': variants.map((v) => v.toJson()).toList(),
    'ratings': ratings,
    'averageRating': ratings,
    'totalReviews': totalReviews,
    'category': category,
    'refundPolicy': refundPolicy,
    'productWeight': productWeight,
    'productWeightUnit': productWeightUnit,
    'status': status,
    'isDeleted': isDeleted,
    if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    'version': version,
  };

  /// Exports in exact structure expected by POST /api/v1/admin/products
  Map<String, dynamic> toAdminCreatePayload() => {
    if (sellerId.isNotEmpty && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(sellerId))
      'sellerId': sellerId,
    'hsnCode': hsnCode.isNotEmpty ? hsnCode : '3808',
    'gst': gst >= 0 ? gst : 0.0,
    'title': title,
    if (brandName.isNotEmpty) 'brandName': brandName,
    if (technicalName.isNotEmpty) 'technicalName': technicalName,
    'description': description.isNotEmpty ? description : title,
    'categoryId': categoryId.isNotEmpty ? categoryId : '6ab4f6f619ec643fd9bf3621',
    if (subCategoryIds.isNotEmpty) 'subCategoryIds': subCategoryIds,
    if (refundPolicy.isNotEmpty) 'refundPolicy': refundPolicy,
    'productWeight': productWeight > 0 ? productWeight : 500.0,
    'productWeightUnit': productWeightUnit.isNotEmpty ? productWeightUnit : 'g',
    'isMarketplace': isMarketplace,
    if (ratings > 0) 'averageRating': ratings,
    if (seo != null && !seo!.isEmpty) 'seo': seo!.toJson(),
    'variants': variants.isNotEmpty
        ? variants.map((v) => v.toAdminPayload()).toList()
        : [
            {
              'label': variant.isNotEmpty ? variant : '500 ml Bottle',
              'unit': unit.isNotEmpty ? unit : 'ml',
              'packSize': int.tryParse(packSize) ?? 500,
              'packQuantity': 1,
              'shippedBy': shippedBy.isNotEmpty ? shippedBy : 'essentialbiocropscience',
              'displayRate': displayRate > 0 ? displayRate : 450.0,
              'printedMrp': printedMrp > 0 ? printedMrp : 500.0,
              'discountRs': discountRs > 0 ? discountRs : 50.0,
              'gstPercentage': gst > 0 ? gst : 5.0,
              'discountPercentage': discountPercentage > 0 ? discountPercentage : 10.0,
              'stock': stock > 0 ? stock : 100,
              'dimensions': [
                {
                  'length': productDimensions.length > 0 ? productDimensions.length : 20.0,
                  'width': productDimensions.width > 0 ? productDimensions.width : 10.0,
                  'height': productDimensions.height > 0 ? productDimensions.height : 10.0,
                  'unit': productDimensions.unit.isNotEmpty ? productDimensions.unit : 'cm',
                },
              ],
            }
          ],
  };

  /// Exports in structure expected by PATCH /api/v1/admin/products/{productId}
  Map<String, dynamic> toAdminUpdatePayload() {
    final payload = <String, dynamic>{};

    if (sellerId.isNotEmpty && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(sellerId)) {
      payload['sellerId'] = sellerId;
    }
    if (hsnCode.isNotEmpty) payload['hsnCode'] = hsnCode;
    if (gst >= 0) payload['gst'] = gst;
    if (title.isNotEmpty) payload['title'] = title;
    if (brandName.isNotEmpty) payload['brandName'] = brandName;
    if (technicalName.isNotEmpty) payload['technicalName'] = technicalName;
    if (description.isNotEmpty) payload['description'] = description;
    if (categoryId.isNotEmpty && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(categoryId)) {
      payload['categoryId'] = categoryId;
    }
    payload['subCategoryIds'] = subCategoryIds;
    if (refundPolicy.isNotEmpty) payload['refundPolicy'] = refundPolicy;
    if (productWeight > 0) payload['productWeight'] = productWeight;
    if (productWeightUnit.isNotEmpty) payload['productWeightUnit'] = productWeightUnit;
    payload['isMarketplace'] = isMarketplace;
    if (ratings > 0) payload['averageRating'] = ratings;
    if (seo != null) payload['seo'] = seo!.toJson();

    if (variants.isNotEmpty) {
      payload['variants'] = variants.map((v) => v.toAdminPayload()).toList();
    }

    return payload;
  }

  /// Exports in standard 38-field flat JSON with canonical keys for loss-free caching and table exports
  Map<String, dynamic> toJson() => {
    'id': id,
    '_id': id,
    'sku': sku,
    'productCode': productCode,
    'Product Code': productCode,
    'hsnCode': hsnCode,
    'HSN Code': hsnCode,
    'sellerId': sellerId,
    'Title': title,
    'title': title,
    'Brand Name': brandName,
    'brandName': brandName,
    'Technical Name': technicalName,
    'technicalName': technicalName,
    'Vendor': vendor,
    'vendor': vendor,
    'Seller Name': sellerName,
    'sellerName': sellerName,
    'Description': description,
    'description': description,
    'Images': images,
    'images': images,
    'ProductImages': productImages.map((p) => p.toJson()).toList(),
    'productImages': productImages.map((p) => p.toJson()).toList(),
    'Technical Content': technicalContent,
    'Features': features,
    'Benefites': benefits,
    'Mode of Action': modeOfAction,
    'Suitable Crop': suitableCrop,
    'Target Pests': targetPests,
    'Target Diseases': targetDiseases,
    'Dosage': dosage,
    'Application Method': applicationMethod,
    'Category': category,
    'category': category,
    'categoryId': categoryId,
    'category_id': categoryId,
    'Collections': collections,
    'Sub Collections': subCollections,
    'assignedCollections': assignedCollections,
    'variants': variants.map((v) => v.toJson()).toList(),
    'Is_Available': isAvailable,
    'Is_featured': isFeatured,
    'isMarketplace': isMarketplace,
    'Varient': variant,
    'Pack Size': packSize,
    'Display Rate': displayRate,
    'Printed MRP': printedMrp,
    'DiscountRS': discountRs,
    'Unit': unit,
    'gst': gst,
    'GST': gst,
    'Discount Percentage': discountPercentage,
    'Shipped By': shippedBy,
    'SWG': swg,
    'Stock': stock,
    'status': status,
    'isDeleted': isDeleted,
    if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
    'Ratings': ratings,
    'ratings': ratings,
    'averageRating': ratings,
    'totalReviews': totalReviews,
    'Refund Policy': refundPolicy,
    'Product Weight': productWeight,
    'Product Weight Unit': productWeightUnit,
    'Dimmensions': dimensions,
    if (seo != null) 'seo': seo!.toJson(),
  };

  Product copyWith({
    String? id,
    String? sku,
    String? productCode,
    String? hsnCode,
    String? sellerId,
    String? title,
    String? brandName,
    String? technicalName,
    String? vendor,
    String? sellerName,
    String? description,
    List<String>? images,
    List<ProductImage>? productImages,
    String? technicalContent,
    String? features,
    List<String>? featuresList,
    String? benefits,
    List<String>? benefitsList,
    String? modeOfAction,
    String? suitableCrop,
    List<String>? suitableCropsList,
    String? targetPests,
    List<String>? targetPestsList,
    String? targetDiseases,
    List<String>? targetDiseasesList,
    String? dosage,
    String? applicationMethod,
    String? category,
    String? categoryId,
    List<String>? subCategoryIds,
    String? collections,
    List<String>? collectionIds,
    String? subCollections,
    List<String>? subCollectionIds,
    List<String>? assignedCollections,
    bool? isAvailable,
    bool? isFeatured,
    bool? isMarketplace,
    List<ProductVariant>? variants,
    String? variant,
    String? packSize,
    double? displayRate,
    double? printedMrp,
    double? discountRs,
    String? unit,
    double? gst,
    double? discountPercentage,
    String? shippedBy,
    String? swg,
    int? stock,
    double? ratings,
    int? totalReviews,
    String? refundPolicy,
    double? productWeight,
    String? productWeightUnit,
    String? dimensions,
    ProductDimensions? productDimensions,
    String? status,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    ProductSeo? seo,
  }) {
    // If variants exist and caller did NOT explicitly pass a full variants list,
    // sync the default variant with any new top-level commercial parameters.
    List<ProductVariant> updatedVariants = variants ?? this.variants;
    if (variants == null &&
        updatedVariants.isNotEmpty &&
        (displayRate != null || printedMrp != null || stock != null || variant != null)) {
      final defaultIdx = updatedVariants.indexWhere((v) => v.isDefault);
      final targetIdx = defaultIdx != -1 ? defaultIdx : 0;
      final cur = updatedVariants[targetIdx];
      final newDisp = displayRate ?? cur.displayRate;
      final newMrp = printedMrp ?? cur.printedMrp;
      final newDisc = (newMrp > newDisp) ? (newMrp - newDisp) : 0.0;
      final newDiscPct = newMrp > 0 ? (newDisc / newMrp * 100) : 0.0;

      final updatedVariant = cur.copyWith(
        displayRate: newDisp,
        printedMrp: newMrp,
        discountRs: discountRs ?? newDisc,
        discountPercentage: discountPercentage ?? newDiscPct,
        stock: stock ?? cur.stock,
        label: variant ?? cur.label,
        unit: unit ?? cur.unit,
        shippedBy: shippedBy ?? cur.shippedBy,
        gstPercentage: gst ?? cur.gstPercentage,
      );

      updatedVariants = List.from(updatedVariants);
      updatedVariants[targetIdx] = updatedVariant;
    }

    return Product(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      productCode: productCode ?? this.productCode,
      hsnCode: hsnCode ?? this.hsnCode,
      sellerId: sellerId ?? this.sellerId,
      title: title ?? this.title,
      brandName: brandName ?? this.brandName,
      technicalName: technicalName ?? this.technicalName,
      vendor: vendor ?? this.vendor,
      sellerName: sellerName ?? this.sellerName,
      description: description ?? this.description,
      images: images ?? this.images,
      productImages: productImages ?? this.productImages,
      technicalContent: technicalContent ?? this.technicalContent,
      featuresList: featuresList ??
          (features != null
              ? features.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : this.featuresList),
      benefitsList: benefitsList ??
          (benefits != null
              ? benefits.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : this.benefitsList),
      modeOfAction: modeOfAction ?? this.modeOfAction,
      suitableCropsList: suitableCropsList ??
          (suitableCrop != null
              ? suitableCrop.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : this.suitableCropsList),
      targetPestsList: targetPestsList ??
          (targetPests != null
              ? targetPests.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : this.targetPestsList),
      targetDiseasesList: targetDiseasesList ??
          (targetDiseases != null
              ? targetDiseases.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
              : this.targetDiseasesList),
      dosage: dosage ?? this.dosage,
      applicationMethod: applicationMethod ?? this.applicationMethod,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      subCategoryIds: subCategoryIds ?? this.subCategoryIds,
      collections: collections ?? this.collections,
      collectionIds: collectionIds ?? this.collectionIds,
      subCollections: subCollections ?? this.subCollections,
      subCollectionIds: subCollectionIds ?? this.subCollectionIds,
      assignedCollections: assignedCollections ?? this.assignedCollections,
      isAvailable: isAvailable ?? this.isAvailable,
      isFeatured: isFeatured ?? this.isFeatured,
      isMarketplace: isMarketplace ?? this.isMarketplace,
      variants: updatedVariants,
      ratings: ratings ?? this.ratings,
      totalReviews: totalReviews ?? this.totalReviews,
      refundPolicy: refundPolicy ?? this.refundPolicy,
      productWeight: productWeight ?? this.productWeight,
      productWeightUnit: productWeightUnit ?? this.productWeightUnit,
      dimensions: dimensions ?? this.dimensions,
      productDimensions: productDimensions ?? this.productDimensions,
      status: status ?? this.status,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      seo: seo ?? this.seo,
      variant: variant ?? _flatVariant,
      packSize: packSize ?? _flatPackSize,
      displayRate: displayRate ?? _flatDisplayRate,
      printedMrp: printedMrp ?? _flatPrintedMrp,
      discountRs: discountRs ?? _flatDiscountRs,
      unit: unit ?? _flatUnit,
      gst: gst ?? _flatGst,
      discountPercentage: discountPercentage ?? _flatDiscountPercentage,
      shippedBy: shippedBy ?? _flatShippedBy,
      swg: swg ?? _flatSwg,
      stock: stock ?? _flatStock,
    );
  }



  @override
  List<Object?> get props => [
    id,
    sku,
    productCode,
    hsnCode,
    sellerId,
    title,
    brandName,
    technicalName,
    vendor,
    sellerName,
    category,
    packSize,
    unit,
    displayRate,
    printedMrp,
    swg,
    productWeight,
    productWeightUnit,
    stock,
    isAvailable,
    isFeatured,
    isMarketplace,
    status,
    isDeleted,
    version,
    seo,
    productImages,
    assignedCollections,
    ratings,
    totalReviews,
  ];
}

// Internal BSON and JSON parsing utilities
double _parseDouble(dynamic val, [double defaultVal = 0.0]) {
  if (val == null) return defaultVal;
  if (val is num) return val.toDouble();
  final s = val.toString();
  final clean = s.replaceAll(RegExp(r'[^0-9.-]'), '');
  return double.tryParse(clean) ?? defaultVal;
}

Map<String, int> _parseSortOrderMap(dynamic raw) {
  if (raw is! Map) return const {};
  final out = <String, int>{};
  raw.forEach((k, v) {
    if (k != null && v is num) {
      out[k.toString()] = v.toInt();
    }
  });
  return out;
}

int _parseInt(dynamic val, [int defaultVal = 0]) {
  if (val == null) return defaultVal;
  if (val is num) return val.toInt();
  final s = val.toString();
  final clean = s.replaceAll(RegExp(r'[^0-9-]'), '');
  return int.tryParse(clean) ?? defaultVal;
}

String _parseString(dynamic val, [String defaultVal = '']) {
  if (val == null) return defaultVal;
  final s = val.toString();
  final match = RegExp(r"""(?:ObjectId|ISODate)\(['"]?([^'"]+)['"]?\)""").firstMatch(s);
  if (match != null) return match.group(1) ?? s;
  return s;
}

List<String> _parseListString(dynamic val) {
  if (val == null) return [];
  if (val is List) {
    return val.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
  }
  if (val is String && val.isNotEmpty) {
    return val.split(RegExp(r'[,•;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }
  return [];
}

/// Paginated products response data model
class ProductPageData extends Equatable {
  final List<Product> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;
  final bool first;
  final bool last;
  final int count;

  const ProductPageData({
    this.content = const [],
    this.page = 0,
    this.size = 20,
    this.totalElements = 0,
    this.totalPages = 0,
    this.first = true,
    this.last = true,
    this.count = 0,
  });

  factory ProductPageData.fromJson(dynamic json) {
    if (json == null) return const ProductPageData();
    if (json is List) {
      final products = json
          .whereType<Map>()
          .map((item) => Product.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      return ProductPageData(
        content: products,
        page: 0,
        size: products.isNotEmpty ? products.length : 20,
        totalElements: products.length,
        totalPages: 1,
        first: true,
        last: true,
        count: products.length,
      );
    }
    if (json is! Map) return const ProductPageData();
    final map = Map<String, dynamic>.from(json);

    List<Product> products = [];
    final rawList = map['content'] ?? map['products'] ?? map['items'];
    if (rawList is List) {
      products = rawList
          .whereType<Map>()
          .map((item) => Product.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }

    return ProductPageData(
      content: products,
      page: _parseInt(map['page'] ?? map['number'], 0),
      size: _parseInt(map['size'] ?? map['pageSize'], products.isNotEmpty ? products.length : 20),
      totalElements: _parseInt(map['totalElements'] ?? map['total'] ?? map['totalCount'], products.length),
      totalPages: _parseInt(map['totalPages'] ?? map['total_pages'], 1),
      first: map['first'] as bool? ?? true,
      last: map['last'] as bool? ?? true,
      count: _parseInt(map['count'] ?? map['numberOfElements'], products.length),
    );
  }

  /// Whether any product in this page has expired signed images
  bool get hasExpiredImages => content.any((p) => p.hasExpiredImages);

  Map<String, dynamic> toJson() => {
    'content': content.map((p) => p.toJson()).toList(),
    'page': page,
    'size': size,
    'totalElements': totalElements,
    'totalPages': totalPages,
    'first': first,
    'last': last,
    'count': count,
  };

  @override
  List<Object?> get props => [
    content,
    page,
    size,
    totalElements,
    totalPages,
    first,
    last,
    count,
  ];
}
