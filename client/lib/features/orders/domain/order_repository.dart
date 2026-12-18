import 'order_models.dart';

abstract class OrderRepository {
  bool get isConfigured;

  Future<OrderPage> listOrders(OrderListQuery query);

  Future<CustomerOrder> getOrder(String id);

  Future<CustomerOrder> createOrder(CreateOrderInput input);

  Future<CustomerOrder> collectOrder(String id);

  Future<CustomerOrder> serveOrder(String id);

  Future<CustomerOrder> cancelOrder(String id, {String? reason});
}
