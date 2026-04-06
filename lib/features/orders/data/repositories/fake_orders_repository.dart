import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';

class FakeOrdersRepository implements OrdersRepository {
  FakeOrdersRepository({
    this.artificialDelay = const Duration(milliseconds: 250),
    List<OrderDetail>? seededOrders,
  }) : _orders = List<OrderDetail>.from(seededOrders ?? _defaultOrders);

  final Duration artificialDelay;
  final List<OrderDetail> _orders;
  int _sequence = 2000;

  static final List<OrderDetail> _defaultOrders = <OrderDetail>[
    OrderDetail(
      id: 'o_1001',
      status: 'DELIVERED',
      merchantName: 'La Pizzería',
      merchantId: 'c_pizza',
      address: 'Av. Mariscal Lopez 123',
      notes: 'Sin cebolla',
      createdAt: DateTime(2026, 2, 10, 20, 30),
      totalAmount: 49.8,
      currency: 'PYG',
      items: <OrderDetailItem>[
        OrderDetailItem(
          productId: 'p_marg',
          productName: 'Pizza Margarita',
          quantity: 2,
          unitPrice: 24.9,
          lineTotal: 49.8,
        ),
      ],
    ),
  ];

  @override
  Future<OrderCreationResult> createOrder({
    required String merchantId,
    required List<OrderItemInput> items,
    String? address,
    String? notes,
  }) async {
    await Future<void>.delayed(artificialDelay);
    if (items.isEmpty) {
      throw const OrderCreationException('Selecciona al menos un producto.');
    }

    final orderId = 'o_${_sequence++}';
    final orderItems = items
        .map(
          (item) => OrderDetailItem(
            productId: item.productId,
            productName: item.productId,
            quantity: item.quantity,
          ),
        )
        .toList(growable: false);
    _orders.insert(
      0,
      OrderDetail(
        id: orderId,
        status: 'CREATED',
        merchantId: merchantId,
        address: address,
        notes: notes,
        createdAt: DateTime.now(),
        items: orderItems,
      ),
    );
    return OrderCreationResult(orderId: orderId, status: 'CREATED');
  }

  @override
  Future<List<OrderSummary>> listOrders({int limit = 20}) async {
    await Future<void>.delayed(artificialDelay);
    return _orders
        .take(limit)
        .map(
          (order) => OrderSummary(
            id: order.id,
            status: order.status,
            itemsCount: order.items.length,
            totalAmount: order.totalAmount,
            currency: order.currency,
            merchantName: order.merchantName,
            merchantImageUrl: null,
            productImageUrls: const <String>[],
            createdAt: order.createdAt,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<OrderDetail> getOrderDetail({required String orderId}) async {
    await Future<void>.delayed(artificialDelay);

    for (final order in _orders) {
      if (order.id == orderId) {
        return order;
      }
    }

    throw const OrderHistoryException('No se encontro el pedido solicitado.');
  }
}
