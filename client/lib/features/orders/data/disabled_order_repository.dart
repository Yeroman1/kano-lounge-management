import '../../auth/domain/auth_failures.dart';
import '../domain/order_models.dart';
import '../domain/order_repository.dart';

class DisabledOrderRepository implements OrderRepository {
  const DisabledOrderRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<OrderPage> listOrders(OrderListQuery query) async => _disabled();

  @override
  Future<CustomerOrder> getOrder(String id) async => _disabled();

  @override
  Future<CustomerOrder> createOrder(CreateOrderInput input) async =>
      _disabled();

  @override
  Future<CustomerOrder> collectOrder(String id) async => _disabled();

  @override
  Future<CustomerOrder> serveOrder(String id) async => _disabled();

  @override
  Future<CustomerOrder> cancelOrder(String id, {String? reason}) async =>
      _disabled();
}
