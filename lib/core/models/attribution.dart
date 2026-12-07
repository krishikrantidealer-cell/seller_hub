class AttributionTouchPoint {
  final String channel;
  final String? utmSource;
  final String? utmMedium;
  final String? utmCampaign;
  final String? utmTerm;
  final String? utmContent;
  final String? utmId;
  final String? fbclid;
  final String? gclid;
  final String? gbraid;
  final String? wbraid;
  final String? srsltid;
  final String? msclkid;
  final String? referrer;
  final String? landingPageUrl;
  final DateTime? visitedAt;

  const AttributionTouchPoint({
    required this.channel,
    this.utmSource,
    this.utmMedium,
    this.utmCampaign,
    this.utmTerm,
    this.utmContent,
    this.utmId,
    this.fbclid,
    this.gclid,
    this.gbraid,
    this.wbraid,
    this.srsltid,
    this.msclkid,
    this.referrer,
    this.landingPageUrl,
    this.visitedAt,
  });

  factory AttributionTouchPoint.fromJson(Map<String, dynamic> json) {
    String? s(String key) {
      final v = json[key]?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return AttributionTouchPoint(
      channel: s('channel') ?? 'Direct',
      utmSource: s('utmSource'),
      utmMedium: s('utmMedium'),
      utmCampaign: s('utmCampaign'),
      utmTerm: s('utmTerm'),
      utmContent: s('utmContent'),
      utmId: s('utmId'),
      fbclid: s('fbclid'),
      gclid: s('gclid'),
      gbraid: s('gbraid'),
      wbraid: s('wbraid'),
      srsltid: s('srsltid'),
      msclkid: s('msclkid'),
      referrer: s('referrer'),
      landingPageUrl: s('landingPageUrl'),
      visitedAt: json['visitedAt'] != null ? DateTime.tryParse(json['visitedAt'].toString())?.toLocal() : null,
    );
  }
}

class AttributionSummaryData {
  final String channel;
  final String? firstTouchChannel;
  final String? utmSource;
  final String? utmMedium;
  final String? utmCampaign;
  final String? utmId;
  final int? daysToConvert;

  const AttributionSummaryData({
    required this.channel,
    this.firstTouchChannel,
    this.utmSource,
    this.utmMedium,
    this.utmCampaign,
    this.utmId,
    this.daysToConvert,
  });

  factory AttributionSummaryData.fromJson(Map<String, dynamic> json) {
    String? s(String key) {
      final v = json[key]?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    return AttributionSummaryData(
      channel: s('channel') ?? 'Direct',
      firstTouchChannel: s('firstTouchChannel'),
      utmSource: s('utmSource'),
      utmMedium: s('utmMedium'),
      utmCampaign: s('utmCampaign'),
      utmId: s('utmId'),
      daysToConvert: (json['daysToConvert'] as num?)?.toInt(),
    );
  }
}

class FullAttributionDetail {
  final String channel;
  final AttributionTouchPoint? firstTouch;
  final AttributionTouchPoint? lastTouch;
  final String? deviceType;
  final String? browser;
  final String? inAppBrowser;
  final String? ipAddress;
  final DateTime? firstVisitAt;
  final DateTime? lastVisitAt;
  final DateTime? convertedAt;
  final int daysToConvert;

  const FullAttributionDetail({
    required this.channel,
    this.firstTouch,
    this.lastTouch,
    this.deviceType,
    this.browser,
    this.inAppBrowser,
    this.ipAddress,
    this.firstVisitAt,
    this.lastVisitAt,
    this.convertedAt,
    this.daysToConvert = 0,
  });

  factory FullAttributionDetail.fromJson(Map<String, dynamic> json) {
    return FullAttributionDetail(
      channel: json['channel']?.toString() ?? 'Direct',
      firstTouch: json['firstTouch'] is Map
          ? AttributionTouchPoint.fromJson(Map<String, dynamic>.from(json['firstTouch'] as Map))
          : null,
      lastTouch: json['lastTouch'] is Map
          ? AttributionTouchPoint.fromJson(Map<String, dynamic>.from(json['lastTouch'] as Map))
          : null,
      deviceType: json['deviceType']?.toString(),
      browser: json['browser']?.toString(),
      inAppBrowser: json['inAppBrowser']?.toString(),
      ipAddress: json['ipAddress']?.toString(),
      firstVisitAt: json['firstVisitAt'] != null ? DateTime.tryParse(json['firstVisitAt'].toString())?.toLocal() : null,
      lastVisitAt: json['lastVisitAt'] != null ? DateTime.tryParse(json['lastVisitAt'].toString())?.toLocal() : null,
      convertedAt: (json['orderAt'] ?? json['convertedAt']) != null
          ? DateTime.tryParse((json['orderAt'] ?? json['convertedAt']).toString())?.toLocal()
          : null,
      daysToConvert: (json['daysToConvert'] as num?)?.toInt() ?? 0,
    );
  }
}
