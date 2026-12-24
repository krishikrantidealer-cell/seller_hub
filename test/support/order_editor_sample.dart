import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/core/models/order.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';
import 'package:seller_hub/logic/category/category_bloc.dart';
import 'package:seller_hub/logic/order/order_bloc.dart';
import 'package:seller_hub/logic/product/product_bloc.dart';

/// Sample data for the order editor. No real orders.
Map<String, dynamic> sampleOrderJson({
  String status = 'CONFIRMED',
  String? awb,
  String paymentType = 'COD',
  double paid = 0,
  double total = 1450,
  int version = 7,
}) =>
    {
      'id': 'o1',
      'version': version,
      'orderNumber': 'SAMPLE-0001',
      'overallStatus': status,
      'placedAt': '2026-12-24T10:00:00',
      'customerSnapshot': {'firstName': 'Sample', 'lastName': 'Customer', 'phoneNumber': '9000000000'},
      'shippingAddress': {
        'name': 'Sample Customer',
        'phoneNumber': '9000000000',
        'villageArea': 'House 4, Main road',
        'address2': 'Near the temple',
        'cityTehsil': 'Jalna',
        'state': 'Maharashtra',
        'pincode': '431203',
      },
      'payment': {'paymentType': paymentType, 'status': paid > 0 ? 'CAPTURED' : 'CREATED', 'amountPaid': paid, 'advanceAmountPaid': paid, 'codDue': total - paid},
      'financialSummary': {'currentOrderTotal': total, 'grossMerchandiseValue': 1500, 'discountTotal': 50},
      'items': [
        {
          'itemOrderId': 'SAMPLE-0001-001', 'productId': 'p1', 'variantId': 'v1', 'quantity': 2, 'unitPrice': 450, 'listPrice': 450, 'lineTotal': 900, 'sellerWillGet': 800,
          'productSnapshot': {'title': 'Neem oil concentrate', 'variantLabel': '1 L'},
        },
        {
          'itemOrderId': 'SAMPLE-0001-002', 'productId': 'p2', 'variantId': 'v2', 'quantity': 1, 'unitPrice': 600, 'listPrice': 600, 'lineTotal': 600, 'sellerWillGet': 500,
          'productSnapshot': {'title': 'Humic acid granules', 'variantLabel': '5 kg'},
        },
      ],
      'sellerFulfillments': [
        {
          'id': 'f1', 'sellerId': 's1', 'status': status, 'sellerSnapshot': {'tradeName': 'Sample Agro'},
          'shipments': [{'trackingNumber': awb, 'bookingReference': 'SR:1'}],
        },
      ],
      'statusHistory': [
        {'status': 'ORDER_CREATED_COD', 'occurredAt': '2026-12-24T10:00:00'},
        if (version > 7)
          {
            'status': 'ORDER_EDITED', 'occurredAt': '2026-12-24T13:30:00', 'actor': 'admin',
            'note': 'Neem oil concentrate (1 L) 2 to 3; Removed Humic acid granules (5 kg) × 1; Added Seaweed extract (500 ml) × 2; Discount ₹50 to ₹100; Total ₹1450 to ₹1850',
          },
      ],
    };

MarketplaceOrder sampleOrder({String paymentType = 'COD', double paid = 0, double total = 1450}) =>
    MarketplaceOrder.fromBackendJson(sampleOrderJson(paymentType: paymentType, paid: paid, total: total));

Product _product(String id, String title, String variantId, String label, double rate, int stock, {String seller = 's1'}) =>
    Product.fromJson({
      'id': id,
      'title': title,
      'sellerId': seller,
      'sellerName': seller == 's1' ? 'Sample Agro' : 'Other shop',
      'status': 'ACTIVE',
      'isAvailable': stock > 0,
      'variants': [
        {'id': variantId, 'label': label, 'displayRate': rate, 'printedMrp': rate, 'stock': stock, 'swg': rate - 50},
      ],
    });

/// Neem oil costs more today than when the sample order was placed, and Humic acid is sold out.
final sampleCatalogue = [
  _product('p1', 'Neem oil concentrate', 'v1', '1 L', 500, 1),
  _product('p2', 'Humic acid granules', 'v2', '5 kg', 600, 0),
  _product('p3', 'Seaweed extract', 'v3', '500 ml', 300, 12),
  _product('p4', 'Mycorrhiza powder', 'v4', '100 g', 220, 40),
  _product('p5', 'Product of another shop', 'v5', '1 kg', 90, 9, seller: 's2'),
];

class _SampleProducts extends ProductBloc {
  _SampleProducts() : super(productRepository: InjectionContainer.instance.productRepository) {
    // ignore: invalid_use_of_visible_for_testing_member
    emit(state.copyWith(allCatalogProducts: sampleCatalogue));
  }
}

List<BlocProvider> sampleProviders() => [
      BlocProvider<AuthBloc>(create: (_) => AuthBloc(authRepository: InjectionContainer.instance.authRepository)),
      BlocProvider<ProductBloc>(create: (_) => _SampleProducts()),
      BlocProvider<CategoryBloc>(
          create: (_) => CategoryBloc(categoryRepository: InjectionContainer.instance.categoryRepository)),
      BlocProvider<OrderBloc>(create: (_) => OrderBloc(apiClient: InjectionContainer.instance.apiClient)),
    ];
