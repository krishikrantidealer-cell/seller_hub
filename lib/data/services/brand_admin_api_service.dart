import 'dart:typed_data';

import '../../core/constants/api_endpoints.dart';
import '../../core/di/injection_container.dart';
import '../../core/models/admin_brand.dart';

class BrandAdminApiService {
  BrandAdminApiService._();
  static final BrandAdminApiService instance = BrandAdminApiService._();
  List<AdminBrand> cachedBrands = const [];

  Future<List<AdminBrand>> listBrands() async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminBrands,
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is List) {
      final list = raw
          .whereType<Map>()
          .map((item) => AdminBrand.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      cachedBrands = list;
      return list;
    }
    return const [];
  }

  Future<AdminBrand> updateBrandVisibility({
    required String brandId,
    required bool adminEnabled,
  }) async {
    final res = await InjectionContainer.instance.apiClient.patch(
      ApiEndpoints.adminBrandVisibility(brandId),
      body: {'adminEnabled': adminEnabled},
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map) {
      return AdminBrand.fromJson(Map<String, dynamic>.from(data));
    }
    throw Exception('Unexpected brand visibility response');
  }

  Future<List<AdminBrand>> recalculateBrands() async {
    final res = await InjectionContainer.instance.apiClient.post(
      ApiEndpoints.adminBrandsRecalculate,
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => AdminBrand.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }
    return const [];
  }

  Future<String> uploadBrandLogo({
    required Uint8List bytes,
    required String filename,
  }) async {
    final res = await InjectionContainer.instance.apiClient.postMultipartFiles(
      ApiEndpoints.adminBrandsUploadLogo,
      fileFieldName: 'file',
      filesBytes: [bytes],
      fileNames: [filename],
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map) {
      final url = (data['logoUrl'] ?? data['url'])?.toString().trim() ?? '';
      if (url.isNotEmpty) return url;
    }
    throw Exception('Failed to upload brand logo');
  }

  Future<AdminBrand> createBrand({
    required String name,
    String? logoUrl,
    bool isOurBrand = false,
    bool adminEnabled = true,
    int? displayOrder,
  }) async {
    final res = await InjectionContainer.instance.apiClient.post(
      ApiEndpoints.adminBrands,
      body: {
        'name': name.trim(),
        if (logoUrl != null && logoUrl.trim().isNotEmpty) 'logoUrl': logoUrl.trim(),
        'isOurBrand': isOurBrand,
        'adminEnabled': adminEnabled,
        if (displayOrder != null) 'displayOrder': displayOrder,
      },
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map) {
      return AdminBrand.fromJson(Map<String, dynamic>.from(data));
    }
    throw Exception('Unexpected create brand response');
  }

  Future<AdminBrand> updateBrand({
    required String brandId,
    required String name,
    String? logoUrl,
    bool? isOurBrand,
    bool? adminEnabled,
    int? displayOrder,
  }) async {
    final res = await InjectionContainer.instance.apiClient.put(
      ApiEndpoints.adminBrand(brandId),
      body: {
        'name': name.trim(),
        'logoUrl': logoUrl?.trim() ?? '',
        if (isOurBrand != null) 'isOurBrand': isOurBrand,
        if (adminEnabled != null) 'adminEnabled': adminEnabled,
        if (displayOrder != null) 'displayOrder': displayOrder,
      },
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map) {
      return AdminBrand.fromJson(Map<String, dynamic>.from(data));
    }
    throw Exception('Unexpected update brand response');
  }

  Future<void> deleteBrand(String brandId) async {
    await InjectionContainer.instance.apiClient.delete(
      ApiEndpoints.adminBrand(brandId),
      requiresAuth: true,
    );
  }
}
