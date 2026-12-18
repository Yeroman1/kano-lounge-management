import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/order_models.dart';
import '../domain/order_repository.dart';

class SupabaseOrderRepository implements OrderRepository {
  SupabaseOrderRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<OrderPage> listOrders(OrderListQuery query) async {
    final uri = Uri(
      path: '/orders',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return OrderPage.fromJson(payload);
  }

  @override
  Future<CustomerOrder> getOrder(String id) async {
    final payload = await _api.get('/orders/$id');
    return _parseOrder(payload);
  }

  @override
  Future<CustomerOrder> createOrder(CreateOrderInput input) async {
    final payload = await _api.post('/orders', body: input.toJson());
    return _parseOrder(payload);
  }

  @override
  Future<CustomerOrder> collectOrder(String id) async {
    final payload = await _api.post('/orders/$id/collect');
    return _parseOrder(payload);
  }

  @override
  Future<CustomerOrder> serveOrder(String id) async {
    final payload = await _api.post('/orders/$id/serve');
    return _parseOrder(payload);
  }

  @override
  Future<CustomerOrder> cancelOrder(String id, {String? reason}) async {
    final trimmed = reason?.trim();
    final payload = await _api.post(
      '/orders/$id/cancel',
      body: {if (trimmed != null && trimmed.isNotEmpty) 'reason': trimmed},
    );
    return _parseOrder(payload);
  }

  CustomerOrder _parseOrder(Map<String, dynamic> payload) {
    final order = payload['order'];
    if (order is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected order response.',
        code: 'ORDER_PARSE_FAILED',
      );
    }
    return CustomerOrder.fromJson(order);
  }
}
