import 'attribution.dart';

class BulkEnquiry {
  final String id;
  final String productName;
  final String packSize;
  final String quantity;
  final String customerName;
  final String customerPhone;
  final String status;
  final String notes;
  final DateTime? createdAt;
  final AttributionSummaryData? attributionSummary;

  const BulkEnquiry({
    required this.id,
    required this.productName,
    required this.packSize,
    required this.quantity,
    required this.customerName,
    required this.customerPhone,
    required this.status,
    required this.notes,
    this.createdAt,
    this.attributionSummary,
  });

  factory BulkEnquiry.fromJson(Map<String, dynamic> json) {
    return BulkEnquiry(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      packSize: json['packSize']?.toString() ?? '',
      quantity: json['quantity']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? '',
      customerPhone: json['customerPhone']?.toString() ?? '',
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
}
