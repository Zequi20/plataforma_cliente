import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/custom_delivery_request.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_history_page.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_tracking_page.dart';
import 'package:y4pido_app/features/orders/presentation/realtime/order_realtime_update.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

void main() {
  testWidgets('el chip del historial refleja el estado recibido por socket', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(
              artificialDelay: Duration.zero,
              seededOrders: const <OrderDetail>[
                OrderDetail(
                  id: '501',
                  status: 'PLACED',
                  items: <OrderDetailItem>[],
                  version: 1,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: OrderHistoryPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recibido'), findsWidgets);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(OrderHistoryPage)),
    );
    container
        .read(orderRealtimeUpdatesProvider.notifier)
        .apply(
          const OrderRealtimeUpdate(
            orderId: '501',
            status: 'ASSIGNED',
            version: 2,
          ),
        );
    await tester.pump();

    expect(find.text('Repartidor asignado'), findsOneWidget);
    expect(find.text('Recibido'), findsNothing);
  });

  testWidgets('el seguimiento de pedido libre refleja el estado por socket', (
    tester,
  ) async {
    const customRequest = CustomDeliveryRequest(
      origin: CustomDeliveryLocation(
        latitude: -25.3,
        longitude: -57.6,
        label: 'Mercado',
      ),
      productDescription: 'Un paquete',
      destination: CustomDeliveryLocation(latitude: -25.31, longitude: -57.61),
      contactPhone: '0981000000',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(
              artificialDelay: Duration.zero,
              seededOrders: const <OrderDetail>[
                OrderDetail(
                  id: 'custom-9',
                  status: 'PLACED',
                  items: <OrderDetailItem>[],
                  version: 1,
                  isCustom: true,
                  customRequest: customRequest,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: OrderTrackingPage(orderId: 'custom-9')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recibido'), findsWidgets);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(OrderTrackingPage)),
    );
    container
        .read(orderRealtimeUpdatesProvider.notifier)
        .apply(
          const OrderRealtimeUpdate(
            orderId: 'custom-9',
            status: 'CANCELED',
            version: 2,
          ),
        );
    await tester.pump();

    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text('Recibido'), findsNothing);
  });

  testWidgets('abre el resumen de entrega cuando el pedido llega a entregado', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(
              artificialDelay: Duration.zero,
              seededOrders: const <OrderDetail>[
                OrderDetail(
                  id: 'delivered-1',
                  status: 'DELIVERED',
                  items: <OrderDetailItem>[
                    OrderDetailItem(
                      productId: 'item-1',
                      productName: 'Pedido entregado',
                      quantity: 1,
                      lineTotal: 25000,
                    ),
                  ],
                  totalAmount: 25000,
                  currency: 'PYG',
                  merchantName: 'Comercio de prueba',
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(
          home: OrderTrackingPage(orderId: 'delivered-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pedido entregado correctamente'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_ticket')),
      findsOneWidget,
    );
    expect(find.text('Pedido #delivered-1'), findsOneWidget);
    expect(find.text('Entregado'), findsOneWidget);
  });
}
