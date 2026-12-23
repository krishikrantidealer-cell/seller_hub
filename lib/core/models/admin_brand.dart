class AdminBrand {
  final String id;
  final String name;
  final String slug;
  final String? logoUrl;
  final String? sellerId;
  final String? sellerCode;

  /// Sellers who have a product of this brand, the one with the most first.
  final List<String> sellerIds;
  final bool isOurBrand;
  final bool adminEnabled;
  final bool effectiveVisible;
  final int totalProducts;
  final int publishedProducts;
  final int draftProducts;
  final int archivedProducts;
  final int displayOrder;
  final String? updatedAt;

  const AdminBrand({
    required this.id,
    required this.name,
    required this.slug,
    this.logoUrl,
    this.sellerId,
    this.sellerCode,
    this.sellerIds = const [],
    this.isOurBrand = false,
    this.adminEnabled = true,
    this.effectiveVisible = false,
    this.totalProducts = 0,
    this.publishedProducts = 0,
    this.draftProducts = 0,
    this.archivedProducts = 0,
    this.displayOrder = 0,
    this.updatedAt,
  });

  factory AdminBrand.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    return AdminBrand(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      logoUrl: json['logoUrl']?.toString(),
      sellerId: json['sellerId']?.toString(),
      sellerCode: json['sellerCode']?.toString(),
      sellerIds: (json['sellerIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      isOurBrand: json['isOurBrand'] == true,
      adminEnabled: json['adminEnabled'] != false,
      effectiveVisible: json['effectiveVisible'] == true,
      totalProducts: parseInt(json['totalProducts']),
      publishedProducts: parseInt(json['publishedProducts']),
      draftProducts: parseInt(json['draftProducts']),
      archivedProducts: parseInt(json['archivedProducts']),
      displayOrder: parseInt(json['displayOrder']),
      updatedAt: json['updatedAt']?.toString(),
    );
  }

  AdminBrand copyWith({
    bool? adminEnabled,
    bool? effectiveVisible,
    int? totalProducts,
    int? publishedProducts,
    int? draftProducts,
    int? archivedProducts,
  }) {
    return AdminBrand(
      id: id,
      name: name,
      slug: slug,
      logoUrl: logoUrl,
      sellerId: sellerId,
      sellerCode: sellerCode,
      sellerIds: sellerIds,
      isOurBrand: isOurBrand,
      adminEnabled: adminEnabled ?? this.adminEnabled,
      effectiveVisible: effectiveVisible ?? this.effectiveVisible,
      totalProducts: totalProducts ?? this.totalProducts,
      publishedProducts: publishedProducts ?? this.publishedProducts,
      draftProducts: draftProducts ?? this.draftProducts,
      archivedProducts: archivedProducts ?? this.archivedProducts,
      displayOrder: displayOrder,
      updatedAt: updatedAt,
    );
  }
}
