import '../../core/constants/api_endpoints.dart';
import '../../core/network/api_client.dart';

class AccessManagementApiService {
  final ApiClient apiClient;

  AccessManagementApiService({required this.apiClient});

  Future<Map<String, dynamic>> getOverview() async {
    final res = await apiClient.get(ApiEndpoints.adminAccessOverview, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<Map<String, dynamic>> getPermissionsCatalog() async {
    final res = await apiClient.get(ApiEndpoints.adminAccessPermissionsCatalog, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<List<Map<String, dynamic>>> getRoles() async {
    final res = await apiClient.get(ApiEndpoints.adminAccessRoles, requiresAuth: true);
    final raw = res['data'] as List? ?? const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> createRole(Map<String, dynamic> body) async {
    final res = await apiClient.post(ApiEndpoints.adminAccessRoles, body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<Map<String, dynamic>> updateRole(String id, Map<String, dynamic> body) async {
    final res = await apiClient.put(ApiEndpoints.adminAccessRoleById(id), body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<Map<String, dynamic>> duplicateRole(String id) async {
    final res = await apiClient.post(ApiEndpoints.adminAccessRoleDuplicate(id), body: const {}, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<void> deleteRole(String id) async {
    await apiClient.delete(ApiEndpoints.adminAccessRoleById(id), requiresAuth: true);
  }

  Future<List<Map<String, dynamic>>> getStaff({
    String? query,
    String? role,
    String? status,
  }) async {
    final params = <String, String>{};
    if (query != null && query.trim().isNotEmpty) params['q'] = query.trim();
    if (role != null && role.isNotEmpty && role != 'ALL') params['role'] = role;
    if (status != null && status.isNotEmpty && status != 'ALL') params['status'] = status;
    final qs = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    final res = await apiClient.get('${ApiEndpoints.adminAccessStaff}$qs', requiresAuth: true);
    final raw = res['data'] as List? ?? const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> getStaffDetail(String id) async {
    final res = await apiClient.get(ApiEndpoints.adminAccessStaffById(id), requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<Map<String, dynamic>> updateStaffAccess(String id, Map<String, dynamic> body) async {
    final res = await apiClient.put(ApiEndpoints.adminAccessStaffAccess(id), body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<void> revokeStaffSessions(String id, {String? reason}) async {
    await apiClient.post(
      ApiEndpoints.adminAccessStaffRevokeSessions(id),
      body: {if (reason != null && reason.isNotEmpty) 'reason': reason},
      requiresAuth: true,
    );
  }

  Future<Map<String, dynamic>> createStaffAccount(Map<String, dynamic> body) async {
    final res = await apiClient.post(ApiEndpoints.adminSalesAgents, body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<Map<String, dynamic>> updateStaffProfile(String id, Map<String, dynamic> body) async {
    final res = await apiClient.put(ApiEndpoints.adminSalesAgentById(id), body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<void> deleteStaffAccount(String id) async {
    await apiClient.delete(ApiEndpoints.adminSalesAgentById(id), requiresAuth: true);
  }

  Future<void> toggleStaffBlocked(String id, bool blocked) async {
    await apiClient.patch(
      ApiEndpoints.adminSalesAgentStatus(id),
      body: {'blocked': blocked},
      requiresAuth: true,
    );
  }

  Future<List<Map<String, dynamic>>> getTempGrants() async {
    final res = await apiClient.get(ApiEndpoints.adminAccessTempGrants, requiresAuth: true);
    final raw = res['data'] as List? ?? const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> createTempGrant(Map<String, dynamic> body) async {
    final res = await apiClient.post(ApiEndpoints.adminAccessTempGrants, body: body, requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }

  Future<void> revokeTempGrant(String id) async {
    await apiClient.post(ApiEndpoints.adminAccessTempGrantRevoke(id), body: const {}, requiresAuth: true);
  }

  Future<Map<String, dynamic>> getAuditLogs({int page = 0, int size = 25, String? action}) async {
    final q = <String>['page=$page', 'size=$size'];
    if (action != null && action.isNotEmpty && action != 'ALL') {
      q.add('action=${Uri.encodeQueryComponent(action)}');
    }
    final res = await apiClient.get('${ApiEndpoints.adminAccessAuditLogs}?${q.join('&')}', requiresAuth: true);
    return Map<String, dynamic>.from(res['data'] as Map? ?? const {});
  }
}
