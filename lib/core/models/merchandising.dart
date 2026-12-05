class MerchandisingSurfaceSummary {
  final String surfaceKey;
  final String surfaceType;
  final String? refId;
  final String? parentRefId;
  final String title;
  final String groupLabel;
  final String imageUrl;
  final bool sectionEnabled;
  final int sectionOrder;
  final int publishedVersion;
  final bool hasUnpublishedDraft;
  final int publishedCount;
  final int draftCount;
  final bool isCustomized;
  final String? publishedAt;
  final String? updatedAt;

  const MerchandisingSurfaceSummary({
    required this.surfaceKey,
    required this.surfaceType,
    this.refId,
    this.parentRefId,
    required this.title,
    required this.groupLabel,
    this.imageUrl = '',
    required this.sectionEnabled,
    required this.sectionOrder,
    required this.publishedVersion,
    required this.hasUnpublishedDraft,
    required this.publishedCount,
    required this.draftCount,
    required this.isCustomized,
    this.publishedAt,
    this.updatedAt,
  });

  factory MerchandisingSurfaceSummary.fromJson(Map<String, dynamic> json) {
    return MerchandisingSurfaceSummary(
      surfaceKey: json['surfaceKey']?.toString() ?? '',
      surfaceType: json['surfaceType']?.toString() ?? 'CUSTOM',
      refId: json['refId']?.toString(),
      parentRefId: json['parentRefId']?.toString(),
      title: json['title']?.toString() ?? json['surfaceKey']?.toString() ?? '',
      groupLabel: json['groupLabel']?.toString() ?? 'Other',
      imageUrl: json['imageUrl']?.toString() ?? '',
      sectionEnabled: json['sectionEnabled'] != false,
      sectionOrder: (json['sectionOrder'] as num?)?.toInt() ?? 0,
      publishedVersion: (json['publishedVersion'] as num?)?.toInt() ?? 0,
      hasUnpublishedDraft: json['hasUnpublishedDraft'] == true,
      publishedCount: (json['publishedCount'] as num?)?.toInt() ?? 0,
      draftCount: (json['draftCount'] as num?)?.toInt() ?? 0,
      isCustomized: json['isCustomized'] == true,
      publishedAt: json['publishedAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class MerchandisingPlacementItem {
  final String productId;
  final int position;
  final bool pinned;
  final bool visible;
  final String? startAt;
  final String? endAt;
  final String title;
  final String sku;
  final String brandName;
  final String sellerName;
  final String status;
  final bool isAvailable;
  final String imageUrl;
  final double price;
  final double mrp;
  final int stock;
  final bool inStock;

  const MerchandisingPlacementItem({
    required this.productId,
    required this.position,
    required this.pinned,
    required this.visible,
    this.startAt,
    this.endAt,
    required this.title,
    required this.sku,
    required this.brandName,
    required this.sellerName,
    required this.status,
    required this.isAvailable,
    required this.imageUrl,
    required this.price,
    required this.mrp,
    required this.stock,
    required this.inStock,
  });

  MerchandisingPlacementItem copyWith({
    int? position,
    bool? pinned,
    bool? visible,
    String? startAt,
    String? endAt,
  }) {
    return MerchandisingPlacementItem(
      productId: productId,
      position: position ?? this.position,
      pinned: pinned ?? this.pinned,
      visible: visible ?? this.visible,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      title: title,
      sku: sku,
      brandName: brandName,
      sellerName: sellerName,
      status: status,
      isAvailable: isAvailable,
      imageUrl: imageUrl,
      price: price,
      mrp: mrp,
      stock: stock,
      inStock: inStock,
    );
  }

  Map<String, dynamic> toPayload() => {
        'productId': productId,
        'pinned': pinned,
        'visible': visible,
        if (startAt != null && startAt!.isNotEmpty) 'startAt': startAt,
        if (endAt != null && endAt!.isNotEmpty) 'endAt': endAt,
      };

  factory MerchandisingPlacementItem.fromJson(Map<String, dynamic> json) {
    return MerchandisingPlacementItem(
      productId: json['productId']?.toString() ?? '',
      position: (json['position'] as num?)?.toInt() ?? 1,
      pinned: json['pinned'] == true,
      visible: json['visible'] != false,
      startAt: json['startAt']?.toString(),
      endAt: json['endAt']?.toString(),
      title: json['title']?.toString() ?? 'Untitled Product',
      sku: json['sku']?.toString() ?? '',
      brandName: json['brandName']?.toString() ?? '',
      sellerName: json['sellerName']?.toString() ?? '',
      status: json['status']?.toString() ?? 'ACTIVE',
      isAvailable: json['isAvailable'] != false,
      imageUrl: json['imageUrl']?.toString() ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      mrp: (json['mrp'] as num?)?.toDouble() ?? 0.0,
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      inStock: json['inStock'] != false,
    );
  }
}

class MerchandisingSurfaceDetail {
  final String surfaceKey;
  final String surfaceType;
  final String title;
  final bool sectionEnabled;
  final int sectionOrder;
  final int version;
  final int publishedVersion;
  final int draftVersion;
  final bool hasUnpublishedDraft;
  final bool isSeededFromCatalog;
  final String? publishedAt;
  final String? updatedAt;
  final List<MerchandisingPlacementItem> placements;

  const MerchandisingSurfaceDetail({
    required this.surfaceKey,
    required this.surfaceType,
    required this.title,
    required this.sectionEnabled,
    required this.sectionOrder,
    required this.version,
    required this.publishedVersion,
    required this.draftVersion,
    required this.hasUnpublishedDraft,
    required this.isSeededFromCatalog,
    this.publishedAt,
    this.updatedAt,
    required this.placements,
  });

  factory MerchandisingSurfaceDetail.fromJson(Map<String, dynamic> json) {
    final rawList = json['placements'] is List ? (json['placements'] as List) : const [];
    return MerchandisingSurfaceDetail(
      surfaceKey: json['surfaceKey']?.toString() ?? '',
      surfaceType: json['surfaceType']?.toString() ?? 'CUSTOM',
      title: json['title']?.toString() ?? '',
      sectionEnabled: json['sectionEnabled'] != false,
      sectionOrder: (json['sectionOrder'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 0,
      publishedVersion: (json['publishedVersion'] as num?)?.toInt() ?? 0,
      draftVersion: (json['draftVersion'] as num?)?.toInt() ?? 0,
      hasUnpublishedDraft: json['hasUnpublishedDraft'] == true,
      isSeededFromCatalog: json['isSeededFromCatalog'] == true,
      publishedAt: json['publishedAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
      placements: rawList
          .whereType<Map>()
          .map((e) => MerchandisingPlacementItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class MerchandisingSnapshotSummary {
  final String id;
  final String surfaceKey;
  final int publishedVersion;
  final int itemCount;
  final String publishedByName;
  final String? note;
  final String? createdAt;

  const MerchandisingSnapshotSummary({
    required this.id,
    required this.surfaceKey,
    required this.publishedVersion,
    required this.itemCount,
    required this.publishedByName,
    this.note,
    this.createdAt,
  });

  factory MerchandisingSnapshotSummary.fromJson(Map<String, dynamic> json) {
    return MerchandisingSnapshotSummary(
      id: json['id']?.toString() ?? '',
      surfaceKey: json['surfaceKey']?.toString() ?? '',
      publishedVersion: (json['publishedVersion'] as num?)?.toInt() ?? 0,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      publishedByName: json['publishedByName']?.toString() ?? 'Admin',
      note: json['note']?.toString(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}
