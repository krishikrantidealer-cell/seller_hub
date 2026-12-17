import '../../core/constants/api_endpoints.dart';
import '../../core/di/injection_container.dart';
import '../../core/models/admin_brand.dart';

class BrandAdminApiService {
  BrandAdminApiService._();
  static final BrandAdminApiService instance = BrandAdminApiService._();

  Future<List<AdminBrand>> listBrands() async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminBrands,
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminBrand.fromJson(Map<String, dynamic>.from(e)))
        .toList();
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
    final data = res['data'] is Map
        ? Map<String, dynamic>.from(res['data'] as Map)
        : <String, dynamic>{};
    return AdminBrand.fromJson(data);
  }

  Future<List<AdminBrand>> recalculateBrands() async {
    final res = await InjectionContainer.instance.apiClient.post(
      ApiEndpoints.adminBrandsRecalculate,
      body: const {},
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminBrand.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
