import '../../core/constants/api_endpoints.dart';
import '../../core/di/injection_container.dart';
import '../../core/models/merchandising.dart';

class MerchandisingApiService {
  MerchandisingApiService._();
  static final MerchandisingApiService instance = MerchandisingApiService._();

  Future<List<MerchandisingSurfaceSummary>> listSurfaces() async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminMerchandisingSurfaces,
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => MerchandisingSurfaceSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<MerchandisingSurfaceDetail> getSurfaceDetail(
    String surfaceKey, {
    String mode = 'draft',
  }) async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminMerchandisingDetail(surfaceKey, mode: mode),
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<MerchandisingSurfaceDetail> saveDraft({
    required String surfaceKey,
    required String surfaceType,
    required String title,
    required int expectedVersion,
    required List<MerchandisingPlacementItem> placements,
  }) async {
    final res = await InjectionContainer.instance.apiClient.put(
      ApiEndpoints.adminMerchandisingDraft(surfaceKey),
      body: {
        'surfaceType': surfaceType,
        'title': title,
        'expectedVersion': expectedVersion,
        'placements': placements.map((e) => e.toPayload()).toList(),
      },
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<MerchandisingSurfaceDetail> publish({
    required String surfaceKey,
    required String surfaceType,
    required String title,
    required int expectedVersion,
    required List<MerchandisingPlacementItem> placements,
    String? note,
  }) async {
    final res = await InjectionContainer.instance.apiClient.post(
      ApiEndpoints.adminMerchandisingPublish(surfaceKey),
      body: {
        'surfaceType': surfaceType,
        'title': title,
        'expectedVersion': expectedVersion,
        'placements': placements.map((e) => e.toPayload()).toList(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<MerchandisingSurfaceDetail> discardDraft(String surfaceKey) async {
    final res = await InjectionContainer.instance.apiClient.delete(
      ApiEndpoints.adminMerchandisingDraft(surfaceKey),
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<MerchandisingSurfaceDetail> updateVisibility(
    String surfaceKey, {
    required bool sectionEnabled,
  }) async {
    final res = await InjectionContainer.instance.apiClient.patch(
      ApiEndpoints.adminMerchandisingVisibility(surfaceKey),
      body: {'sectionEnabled': sectionEnabled},
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<List<MerchandisingSnapshotSummary>> listSnapshots(String surfaceKey) async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminMerchandisingSnapshots(surfaceKey),
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => MerchandisingSnapshotSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<MerchandisingSurfaceDetail> revertSnapshot(
    String surfaceKey,
    int version, {
    bool publishNow = false,
  }) async {
    final res = await InjectionContainer.instance.apiClient.post(
      ApiEndpoints.adminMerchandisingRevert(surfaceKey, version, publishNow: publishNow),
      body: const {},
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return MerchandisingSurfaceDetail.fromJson(data);
  }

  Future<List<Map<String, dynamic>>> getProductPlacements(String productId) async {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminMerchandisingProductPlacements(productId),
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
}
