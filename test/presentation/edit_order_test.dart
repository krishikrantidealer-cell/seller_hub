import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/order.dart';
import 'package:seller_hub/presentation/dashboard/views/admin_create_order_view.dart';
import 'package:seller_hub/presentation/dashboard/views/order_detail_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/order_editor_sample.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

void main() {
  final sent = <Map<String, dynamic>>[];
  late http.Response Function() onSave;
  var onServer = sampleOrderJson();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'auth_access_token': 'x.eyJleHAiOjQxMDI0NDQ4MDB9.x'});
    await InjectionContainer.instance.init(
      httpClient: MockClient((request) async {
        if (request.method == 'PUT') {
          expect(request.url.path, endsWith('/api/v1/admin/orders/o1'));
          sent.add(jsonDecode(request.body) as Map<String, dynamic>);
          return onSave();
        }
        if (request.url.path.endsWith('/orders/o1')) return _json({'data': onServer});
        return _json({'message': 'none'}, 404);
      }),
    );
  });
  setUp(() {
    sent.clear();
    onServer = sampleOrderJson();
    onSave = () => _json({'message': 'Order updated', 'data': sampleOrderJson(version: 8)});
  });

  Future<List<String>> open(WidgetTester tester, MarketplaceOrder order) async {
    tester.view
      ..physicalSize = const Size(1600, 1500)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final saved = <String>[];
    await tester.pumpWidget(MultiBlocProvider(
      providers: sampleProviders(),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AdminCreateOrderView.edit(
              order: order,
              onBack: () {},
              onOrderSaved: (order, message) => saved.add('${order.version} $message'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return saved;
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save changes').first);
    // The button keeps turning until the page is closed, so there is nothing to settle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder rowButton(String title, IconData icon) => find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(Row)).first,
        matching: find.byIcon(icon),
      );

  testWidgets('starts from the saved order and sends it back unchanged', (tester) async {
    final saved = await open(tester, sampleOrder());
    expect(find.text('Product of another shop'), findsNothing);
    expect(find.text('1 L • ₹450 each'), findsOneWidget);
    await save(tester);
    expect(sent.single['version'], 7);
    expect(sent.single['discountAmount'], 50);
    expect(sent.single['items'], [
      {'itemOrderId': 'SAMPLE-0001-001', 'variantId': 'v1', 'quantity': 2},
      {'itemOrderId': 'SAMPLE-0001-002', 'variantId': 'v2', 'quantity': 1},
    ]);
    expect((sent.single['shippingAddress'] as Map)['villageArea'], 'House 4, Main road');
    expect((sent.single['shippingAddress'] as Map)['address2'], 'Near the temple');
    expect(sent.single.containsKey('payment'), isFalse);
    expect(sent.single.containsKey('collectOnDelivery'), isFalse);
    expect(saved, ['8 Order updated']);
  });

  testWidgets('changes quantities within the stock and adds and removes products', (tester) async {
    await open(tester, sampleOrder());
    // One piece is left in stock on top of the two this order already holds.
    await tester.tap(rowButton('1 L • ₹450 each', Icons.add_circle_outline).last);
    await tester.pump();
    await tester.tap(rowButton('1 L • ₹450 each', Icons.add_circle_outline).last);
    await tester.pump();
    expect(find.textContaining('Maximum available stock (3)'), findsOneWidget);
    await tester.tap(rowButton('5 kg • ₹600 each', Icons.remove_circle_outline).last);
    await tester.pump();
    await tester.tap(find.text('500 ml'));
    await tester.pump();
    expect(find.text('500 ml • ₹300 each'), findsOneWidget);
    // Sold out in the shop, but this order still holds its piece, at the old price and on the old line.
    await tester.tap(find.text('5 kg'));
    await tester.pump();
    await save(tester);
    expect(sent.single['items'], [
      {'itemOrderId': 'SAMPLE-0001-001', 'variantId': 'v1', 'quantity': 3},
      {'variantId': 'v3', 'quantity': 1},
      {'itemOrderId': 'SAMPLE-0001-002', 'variantId': 'v2', 'quantity': 1},
    ]);
  });

  testWidgets('shows what to return when more was paid than the new total', (tester) async {
    await open(tester, sampleOrder(paymentType: 'PREPAID', paid: 1450));
    await tester.tap(rowButton('5 kg • ₹600 each', Icons.remove_circle_outline).last);
    await tester.pump();
    expect(find.text('To return to the customer'), findsOneWidget);
    expect(find.text('₹600.00'), findsOneWidget);
  });

  testWidgets('records a payment, but not more than is left to pay', (tester) async {
    await open(tester, sampleOrder());
    await tester.tap(find.text('Add a payment you received'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Amount (₹) *'), '2000');
    await tester.enterText(find.widgetWithText(TextField, 'UTR / reference *'), 'UTR1');
    await save(tester);
    expect(sent, isEmpty);
    expect(find.textContaining('up to ₹1450'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Amount (₹) *'), '500');
    await save(tester);
    expect(sent.single['payment'], containsPair('amount', 500));
    expect(sent.single['payment'], containsPair('transactionReference', 'UTR1'));
  });

  testWidgets('keeps charges that have no product line', (tester) async {
    await open(tester, sampleOrder(total: 1560));
    expect(find.text('Delivery and other charges'), findsOneWidget);
    expect(find.text('₹60.00'), findsOneWidget);
    await save(tester);
    expect(sent.single['discountAmount'], 0);
  });

  testWidgets('stays open and says why when saving is refused', (tester) async {
    onSave = () => _json({'message': 'A courier is already booked.'}, 409);
    final saved = await open(tester, sampleOrder());
    await save(tester);
    expect(find.textContaining('A courier is already booked'), findsOneWidget);
    expect(find.text('Save changes'), findsWidgets);
    expect(saved, isEmpty);
  });

  test('an order can be edited until a courier is booked', () {
    bool canEdit(String status, [String? awb]) =>
        MarketplaceOrder.fromBackendJson(sampleOrderJson(status: status, awb: awb)).canEdit;
    expect(['PENDING', 'PENDING_PAYMENT', 'CONFIRMED', 'PROCESSING', 'PACKED'].every(canEdit), isTrue);
    expect(['DISPATCHED', 'DELIVERED', 'CANCELLED', 'RTO_INITIATED'].any(canEdit), isFalse);
    expect(canEdit('CONFIRMED', 'AWB1'), isFalse);
  });

  testWidgets('the order page asks for the latest state before it opens the editor', (tester) async {
    tester.view
      ..physicalSize = const Size(1800, 1500)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <int>[];
    Widget page(ValueChanged<MarketplaceOrder>? onEdit) => MultiBlocProvider(
          providers: sampleProviders(),
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: OrderDetailView(order: sampleOrder(), onBack: () {}, onEditOrder: onEdit),
              ),
            ),
          ),
        );
    await tester.pumpWidget(page((order) => opened.add(order.version)));
    await tester.pumpAndSettle();
    onServer = sampleOrderJson(version: 9);
    await tester.tap(find.text('Edit order'));
    await tester.pumpAndSettle();
    expect(opened, [9]);

    onServer = sampleOrderJson(awb: 'AWB1');
    await tester.tap(find.text('Edit order'));
    await tester.pumpAndSettle();
    expect(opened, [9]);
    expect(find.textContaining("can't be changed any more"), findsOneWidget);

    await tester.pumpWidget(page(null));
    await tester.pumpAndSettle();
    expect(find.text('Edit order'), findsNothing);
  });
}
