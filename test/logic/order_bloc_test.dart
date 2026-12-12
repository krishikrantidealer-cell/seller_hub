import 'package:flutter_test/flutter_test.dart';
import 'package:seller_hub/core/network/api_client.dart';
import 'package:seller_hub/core/network/websocket_service.dart';
import 'package:seller_hub/core/storage/token_storage.dart';
import 'package:seller_hub/logic/order/order_bloc.dart';
import 'package:seller_hub/logic/order/order_event.dart';
import 'package:seller_hub/logic/order/order_state.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(tokenStorage: TokenStorage());

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool requiresAuth = false,
    int retries = 1,
  }) async {
    return {
      'success': true,
      'data': {'content': [], 'totalPages': 1, 'totalElements': 0},
    };
  }
}

void main() {
  test('ResetAdminOrders resets state cleanly', () async {
    final bloc = OrderBloc(
      apiClient: _FakeApiClient(),
      webSocketService: WebSocketService(),
    );
    bloc.add(const LoadAdminOrders());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    bloc.add(const ResetAdminOrders());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(bloc.state.status, AdminOrderStatus.initial);
    expect(bloc.state.orders, isEmpty);
    await bloc.close();
  });
}
