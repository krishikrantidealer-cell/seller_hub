import '../../core/di/injection_container.dart';
import '../../core/models/bulk_enquiry.dart';

class BulkEnquiryApiService {
  BulkEnquiryApiService._();
  static final BulkEnquiryApiService instance = BulkEnquiryApiService._();

  Future<List<BulkEnquiry>> listEnquiries() async {
    final res = await InjectionContainer.instance.apiClient.get(
      '/api/v1/admin/bulk-enquiries',
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => BulkEnquiry.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<BulkEnquiry> updateEnquiry(
    String id, {
    String? status,
    String? notes,
  }) async {
    final body = <String, dynamic>{};
    if (status != null) body['status'] = status;
    if (notes != null) body['notes'] = notes;
    final res = await InjectionContainer.instance.apiClient.patch(
      '/api/v1/admin/bulk-enquiries/$id',
      body: body,
      requiresAuth: true,
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return BulkEnquiry.fromJson(data);
  }

  Future<void> deleteEnquiry(String id) async {
    await InjectionContainer.instance.apiClient.delete(
      '/api/v1/admin/bulk-enquiries/$id',
      requiresAuth: true,
    );
  }
}
