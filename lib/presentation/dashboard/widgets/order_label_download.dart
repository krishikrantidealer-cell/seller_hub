import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/core/constants/api_endpoints.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/order.dart';
import 'package:seller_hub/core/utils/file_download_helper.dart';

/// Downloads an order's shipping label as a PDF. The backend marks an order
/// that is not packed yet as PACKED; [onOrderUpdated] receives the change.
Future<void> downloadOrderLabel(
  BuildContext context,
  MarketplaceOrder order, {
  ValueChanged<MarketplaceOrder>? onOrderUpdated,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message, Color color) => messenger.showSnackBar(
        SnackBar(
          content: Text(message, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
        ),
      );

  try {
    final res = await InjectionContainer.instance.apiClient.get(
      ApiEndpoints.adminOrderLabel(order.id),
      requiresAuth: true,
    );
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : const <String, dynamic>{};
    final pdf = data['pdfBase64']?.toString() ?? '';
    final url = data['labelUrl']?.toString() ?? '';

    if (pdf.isNotEmpty) {
      downloadBytes(base64Decode(pdf), 'Shiprocket_Label_${order.orderNumber}.pdf', mimeType: 'application/pdf');
    } else if (url.startsWith('http')) {
      openLink(url);
    } else {
      throw Exception('Shiprocket did not give a label. Please try again in a few minutes.');
    }

    onOrderUpdated?.call(order.copyWith(
      orderStatus: data['overallStatus']?.toString() ?? order.orderStatus,
      labelReference: url.isEmpty ? order.labelReference : url,
    ));
    final done = pdf.isNotEmpty ? 'Shipping label downloaded' : 'Shipping label opened in a new tab';
    say(data['transitionedToPacked'] == true ? '$done. Order marked PACKED.' : '$done.', const Color(0xFF059669));
  } catch (e) {
    say(e.toString().replaceFirst('Exception: ', ''), const Color(0xFFDC2626));
  }
}
