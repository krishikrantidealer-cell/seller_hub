import 'attribution.dart';

class PartnerLead {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String city;
  final String state;
  final String pincode;
  final String country;
  final String companyName;
  final String webAddress;
  final String companyActivities;
  final String productCategories;
  final String approxSkuCount;
  final String gstNumber;
  final String status;
  final String notes;
  final DateTime? createdAt;
  final AttributionSummaryData? attributionSummary;

  const PartnerLead({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.city,
    this.state = '',
    this.pincode = '',
    required this.country,
    required this.companyName,
    required this.webAddress,
    required this.companyActivities,
    this.productCategories = '',
    this.approxSkuCount = '',
    this.gstNumber = '',
    required this.status,
    required this.notes,
    this.createdAt,
    this.attributionSummary,
  });

  factory PartnerLead.fromJson(Map<String, dynamic> json) {
    return PartnerLead(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      pincode: json['pincode']?.toString() ?? '',
      country: json['country']?.toString() ?? 'India',
      companyName: json['companyName']?.toString() ?? '',
      webAddress: json['webAddress']?.toString() ?? '',
      companyActivities: json['companyActivities']?.toString() ?? '',
      productCategories: json['productCategories']?.toString() ?? '',
      approxSkuCount: json['approxSkuCount']?.toString() ?? '',
      gstNumber: json['gstNumber']?.toString() ?? '',
      status: (json['status']?.toString() ?? 'NEW').toUpperCase(),
      notes: json['notes']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())?.toLocal()
          : null,
      attributionSummary: json['attributionSummary'] is Map
          ? AttributionSummaryData.fromJson(
              Map<String, dynamic>.from(json['attributionSummary'] as Map),
            )
          : null,
    );
  }

  PartnerLead copyWith({
    String? status,
    String? notes,
  }) {
    return PartnerLead(
      id: id,
      name: name,
      phone: phone,
      email: email,
      city: city,
      state: state,
      pincode: pincode,
      country: country,
      companyName: companyName,
      webAddress: webAddress,
      companyActivities: companyActivities,
      productCategories: productCategories,
      approxSkuCount: approxSkuCount,
      gstNumber: gstNumber,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      attributionSummary: attributionSummary,
    );
  }
}
