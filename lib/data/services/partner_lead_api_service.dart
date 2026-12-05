import '../../core/di/injection_container.dart';
import '../../core/models/partner_lead.dart';

class PartnerLeadApiService {
  PartnerLeadApiService._();
  static final PartnerLeadApiService instance = PartnerLeadApiService._();

  Future<List<PartnerLead>> listLeads() async {
    final res = await InjectionContainer.instance.apiClient.get(
      '/api/v1/admin/partner-leads',
      requiresAuth: true,
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => PartnerLead.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<PartnerLead> updateLead(
    String id, {
    String? status,
    String? notes,
  }) async {
    final body = <String, dynamic>{};
    if (status != null) body['status'] = status;
    if (notes != null) body['notes'] = notes;
    final res = await InjectionContainer.instance.apiClient.patch(
      '/api/v1/admin/partner-leads/$id',
      body: body,
      requiresAuth: true,
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : <String, dynamic>{};
    return PartnerLead.fromJson(data);
  }

  Future<void> deleteLead(String id) async {
    await InjectionContainer.instance.apiClient.delete(
      '/api/v1/admin/partner-leads/$id',
      requiresAuth: true,
    );
  }
}
