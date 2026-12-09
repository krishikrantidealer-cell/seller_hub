import 'dart:typed_data';
import '../../core/constants/api_endpoints.dart';
import '../../core/models/attribution.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/file_download_helper.dart';

class MarketingApiService {
  final ApiClient _api;

  MarketingApiService({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  Future<int> getLiveVisitors() async {
    final data = await getLiveVisitorsDetails();
    if (data['liveVisitors'] is num) {
      return (data['liveVisitors'] as num).toInt();
    }
    return 0;
  }

  Future<Map<String, dynamic>> getLiveVisitorsDetails() async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingLiveVisitors,
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getOrders({
    required String from,
    required String to,
    String? channel,
    String? campaign,
    String? orderStatus,
    String? paymentStatus,
    String? deviceType,
    String? state,
    String? pincode,
    String? query,
    int page = 0,
    int size = 25,
  }) async {
    final params = <String, dynamic>{
      'from': from,
      'to': to,
      'page': page,
      'size': size,
    };
    if (channel != null && channel.trim().isNotEmpty) {
      params['channel'] = channel.trim();
    }
    if (campaign != null && campaign.trim().isNotEmpty) {
      params['campaign'] = campaign.trim();
    }
    if (orderStatus != null && orderStatus.trim().isNotEmpty) {
      params['orderStatus'] = orderStatus.trim();
    }
    if (paymentStatus != null && paymentStatus.trim().isNotEmpty) {
      params['paymentStatus'] = paymentStatus.trim();
    }
    if (deviceType != null && deviceType.trim().isNotEmpty) {
      params['deviceType'] = deviceType.trim();
    }
    if (state != null && state.trim().isNotEmpty) {
      params['state'] = state.trim();
    }
    if (pincode != null && pincode.trim().isNotEmpty) {
      params['pincode'] = pincode.trim();
    }
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }
    final res = await _api.get(
      ApiEndpoints.adminMarketingOrders,
      queryParameters: params,
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getOrderAttributionRaw(String orderId) async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingOrderAttribution(orderId),
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getDeliveries({
    String? target,
    String? status,
  }) async {
    final qp = <String, dynamic>{};
    if (target != null && target.isNotEmpty) qp['target'] = target;
    if (status != null && status.isNotEmpty) qp['status'] = status;
    final res = await _api.get(
      ApiEndpoints.adminMarketingDeliveries,
      queryParameters: qp.isEmpty ? null : qp,
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> retryDelivery(String id) async {
    final res = await _api.post(
      ApiEndpoints.adminMarketingRetryDelivery(id),
      body: const {},
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getOverview({
    required String from,
    required String to,
    String? channel,
    String? orderStatus,
    String? paymentStatus,
    String? deviceType,
    String? state,
    String? pincode,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) params['channel'] = channel.trim();
    if (orderStatus != null && orderStatus.trim().isNotEmpty) params['orderStatus'] = orderStatus.trim();
    if (paymentStatus != null && paymentStatus.trim().isNotEmpty) params['paymentStatus'] = paymentStatus.trim();
    if (deviceType != null && deviceType.trim().isNotEmpty) params['deviceType'] = deviceType.trim();
    if (state != null && state.trim().isNotEmpty) params['state'] = state.trim();
    if (pincode != null && pincode.trim().isNotEmpty) params['pincode'] = pincode.trim();

    final res = await _api.get(
      ApiEndpoints.adminMarketingOverview,
      queryParameters: params,
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getTrends({
    required String from,
    required String to,
    String? channel,
    String? orderStatus,
    String? paymentStatus,
    String? deviceType,
    String? state,
    String? pincode,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) params['channel'] = channel.trim();
    if (orderStatus != null && orderStatus.trim().isNotEmpty) params['orderStatus'] = orderStatus.trim();
    if (paymentStatus != null && paymentStatus.trim().isNotEmpty) params['paymentStatus'] = paymentStatus.trim();
    if (deviceType != null && deviceType.trim().isNotEmpty) params['deviceType'] = deviceType.trim();
    if (state != null && state.trim().isNotEmpty) params['state'] = state.trim();
    if (pincode != null && pincode.trim().isNotEmpty) params['pincode'] = pincode.trim();

    final res = await _api.get(
      ApiEndpoints.adminMarketingTrends,
      queryParameters: params,
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getChannels({
    required String from,
    required String to,
  }) async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingChannels,
      queryParameters: {'from': from, 'to': to},
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> getCampaigns({
    required String from,
    required String to,
    String? channel,
    String? query,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) {
      params['channel'] = channel.trim();
    }
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }
    final res = await _api.get(
      ApiEndpoints.adminMarketingCampaigns,
      queryParameters: params,
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> getLandingPages({
    required String from,
    required String to,
    String? channel,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) {
      params['channel'] = channel.trim();
    }
    final res = await _api.get(
      ApiEndpoints.adminMarketingLandingPages,
      queryParameters: params,
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<FullAttributionDetail?> getOrderAttribution(String orderId) async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingOrderAttribution(orderId),
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map && data.isNotEmpty) {
      return FullAttributionDetail.fromJson(Map<String, dynamic>.from(data));
    }
    return null;
  }

  Future<FullAttributionDetail?> getLeadAttribution(
    String leadType,
    String leadId,
  ) async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingLeadAttribution(leadType, leadId),
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is Map && data.isNotEmpty) {
      return FullAttributionDetail.fromJson(Map<String, dynamic>.from(data));
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getRules() async {
    final res = await _api.get(
      ApiEndpoints.adminMarketingRules,
      requiresAuth: true,
    );
    final data = res['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> createRule({
    required int priority,
    required String channelName,
    String? sourcePattern,
    String? mediumPattern,
    String? clickIdKey,
    bool active = true,
  }) async {
    final res = await _api.post(
      ApiEndpoints.adminMarketingRules,
      body: {
        'priority': priority,
        'channelName': channelName,
        if (sourcePattern != null && sourcePattern.trim().isNotEmpty)
          'sourcePattern': sourcePattern.trim(),
        if (mediumPattern != null && mediumPattern.trim().isNotEmpty)
          'mediumPattern': mediumPattern.trim(),
        if (clickIdKey != null && clickIdKey.trim().isNotEmpty)
          'clickIdKey': clickIdKey.trim(),
        'active': active,
      },
      requiresAuth: true,
    );
    final data = res['data'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<void> deleteRule(String id) async {
    await _api.delete(
      ApiEndpoints.adminMarketingRuleById(id),
      requiresAuth: true,
    );
  }

  Future<void> downloadAttributionCsv({
    required String from,
    required String to,
    String? channel,
    String? campaign,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) {
      params['channel'] = channel.trim();
    }
    if (campaign != null && campaign.trim().isNotEmpty) {
      params['campaign'] = campaign.trim();
    }
    final response = await _api.getRaw(
      ApiEndpoints.adminMarketingExportCsv,
      queryParameters: params,
      requiresAuth: true,
    );
    final bytes = Uint8List.fromList(response.bodyBytes);
    downloadBytes(bytes, 'ebs_marketing_attribution_${from}_to_$to.csv');
  }

  Future<void> downloadChannelsCsv({
    required String from,
    required String to,
  }) async {
    final response = await _api.getRaw(
      ApiEndpoints.adminMarketingExportChannelsCsv,
      queryParameters: {'from': from, 'to': to},
      requiresAuth: true,
    );
    final bytes = Uint8List.fromList(response.bodyBytes);
    downloadBytes(bytes, 'ebs_marketing_channels_${from}_to_$to.csv');
  }

  Future<void> downloadCampaignsCsv({
    required String from,
    required String to,
    String? channel,
    String? query,
  }) async {
    final params = <String, dynamic>{'from': from, 'to': to};
    if (channel != null && channel.trim().isNotEmpty) {
      params['channel'] = channel.trim();
    }
    if (query != null && query.trim().isNotEmpty) {
      params['q'] = query.trim();
    }
    final response = await _api.getRaw(
      ApiEndpoints.adminMarketingExportCampaignsCsv,
      queryParameters: params,
      requiresAuth: true,
    );
    final bytes = Uint8List.fromList(response.bodyBytes);
    downloadBytes(bytes, 'ebs_marketing_campaigns_${from}_to_$to.csv');
  }
}
