import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/order.dart';
import 'package:seller_hub/presentation/dashboard/views/orders_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

MarketplaceOrder _order(String status, {String? awb, String? label}) => MarketplaceOrder.fromBackendJson({
      'id': 'o1',
      'orderNumber': 'SAMPLE-1',
      'overallStatus': status,
      'placedAt': '2026-12-23T10:00:00',
      'customerSnapshot': {'name': 'Sample Customer', 'phone': '9000000000'},
      'shippingAddress': {'name': 'Sample Customer', 'pincode': '412207'},
      'payment': {'paymentType': 'PREPAID', 'status': 'CAPTURED'},
      'financialSummary': {'currentOrderTotal': 900.0},
      'items': [
        {'itemOrderId': 'i1', 'quantity': 1, 'unitPrice': 900.0, 'lineTotal': 900.0, 'productSnapshot': {'title': 'Sample'}},
      ],
      'sellerFulfillments': [
        {
          'id': 'f1',
          'sellerId': 's1',
          'status': status,
          'shipments': [
            {'trackingNumber': awb, 'labelReference': label},
          ],
        },
      ],
    });

void main() {
  late http.Response answer;
  final paths = <String>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'auth_access_token': 'x.eyJleHAiOjQxMDI0NDQ4MDB9.x'});
    await InjectionContainer.instance.init(
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        return answer;
      }),
    );
  });
  setUp(paths.clear);

  Future<List<MarketplaceOrder>> pressInTable(WidgetTester tester, MarketplaceOrder order) async {
    tester.view
      ..physicalSize = const Size(1800, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final updates = <MarketplaceOrder>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: OrdersView(
          orders: [order],
          onSelectOrder: (_) => fail('The label button must not just open the order'),
          onOrderUpdated: updates.add,
        ),
      ),
    ));
    await tester.tap(find.byTooltip(order.labelMarksPacked ? 'Download Label & Mark Packed' : 'Download Label'));
    await tester.pumpAndSettle();
    return updates;
  }

  test('label is offered once a courier is booked, saved or not, until pickup', () {
    expect(_order('CONFIRMED').canDownloadLabel, isFalse);
    expect(_order('CONFIRMED', awb: 'A1').canDownloadLabel, isTrue);
    expect(_order('CONFIRMED', awb: 'A1').labelMarksPacked, isTrue);
    expect(_order('PACKED', awb: 'A1').labelMarksPacked, isFalse);
    expect(_order('DELIVERED', awb: 'A1').canDownloadLabel, isFalse);
    expect(_order('DELIVERED', awb: 'A1', label: 'https://x/1.pdf').canDownloadLabel, isTrue);
  });

  testWidgets('the table button downloads the label and updates the order', (tester) async {
    answer = http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'labelUrl': 'https://labels.example/1.pdf',
            'pdfBase64': base64Encode(utf8.encode('%PDF-1.4')),
            'overallStatus': 'PACKED',
            'transitionedToPacked': true,
          },
        }),
        200);
    final updates = await pressInTable(tester, _order('CONFIRMED', awb: 'A1'));
    expect(paths, ['/api/v1/admin/orders/o1/label']);
    expect(find.text('Shipping label downloaded. Order marked PACKED.'), findsOneWidget);
    expect(updates.single.orderStatus, 'PACKED');
    expect(updates.single.hasLabel, isTrue);
  });

  testWidgets('never claims a download without a label', (tester) async {
    answer = http.Response(jsonEncode({'success': true, 'data': {'overallStatus': 'PACKED'}}), 200);
    final updates = await pressInTable(tester, _order('PACKED', awb: 'A1'));
    expect(find.textContaining('did not give a label'), findsOneWidget);
    expect(find.textContaining('downloaded'), findsNothing);
    expect(updates, isEmpty);
  });
}
