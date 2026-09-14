import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/ui/app_tokens.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/presentation/models/order_checkout_result.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_confirmation_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

const _deliveryOrder = OrderConfirmationData(
  orderId: 'order-123456',
  status: 'ORDER_CREATED',
  items: <OrderConfirmationItem>[
    OrderConfirmationItem(
      name: 'Hamburguesa clásica con un nombre especialmente largo',
      quantity: 2,
      lineTotal: 50000,
    ),
    OrderConfirmationItem(
      name: 'Gaseosa 500 ml',
      quantity: 1,
      lineTotal: 10000,
    ),
  ],
  totalAmount: 10000000,
  currency: 'PYG',
  fulfillmentType: OrderFulfillmentType.delivery,
  merchantName: 'Hamburguesas del Centro',
  address: 'GPS -25.300000, -57.660000',
  notes: 'Tocar el timbre azul y dejar en portería.',
  estimatedDeliveryMinutes: 35,
);

void main() {
  testWidgets('shows a complete delivery receipt without technical values', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(home: OrderConfirmationPage(order: _deliveryOrder)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pedido realizado correctamente'), findsOneWidget);
    expect(find.text('Tu pedido fue registrado con éxito.'), findsOneWidget);
    expect(find.text('COMPROBANTE DE PEDIDO'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_ticket')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('Pedido #order-123456'), findsOneWidget);
    expect(find.text('₲ 10.000.000'), findsOneWidget);
    expect(
      find.text('Hamburguesa clásica con un nombre especialmente largo'),
      findsOneWidget,
    );
    expect(find.text('2 ×'), findsOneWidget);
    expect(find.text('1 ×'), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('order_confirmation_content')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entrega a domicilio'), findsOneWidget);
    expect(find.text('GPS -25.300000, -57.660000'), findsOneWidget);
    expect(find.text('~35 min'), findsOneWidget);
    expect(find.byIcon(Icons.delivery_dining_rounded), findsOneWidget);
    expect(find.byIcon(Icons.local_shipping_rounded), findsNothing);
    expect(
      find.text('Tocar el timbre azul y dejar en portería.'),
      findsOneWidget,
    );
    expect(find.text('Recibido'), findsOneWidget);
    expect(find.text('ORDER_CREATED'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('omits empty delivery fields for pickup orders', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OrderConfirmationPage(
          order: OrderConfirmationData(
            orderId: 'pickup-7',
            status: 'CREATED',
            items: <OrderConfirmationItem>[
              OrderConfirmationItem(
                name: 'Café molido',
                quantity: 1,
                lineTotal: 45000,
              ),
            ],
            totalAmount: 45000,
            currency: 'PYG',
            fulfillmentType: OrderFulfillmentType.pickup,
            merchantName: 'Mercado Local',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('order_confirmation_content')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retiro en local'), findsOneWidget);
    expect(find.text('Retira tu pedido en Mercado Local.'), findsOneWidget);
    expect(find.text('Dirección de entrega'), findsNothing);
    expect(find.text('Tiempo estimado'), findsNothing);
    expect(find.text('Indicaciones'), findsNothing);
    expect(find.textContaining('undefined'), findsNothing);
    expect(find.textContaining('null'), findsNothing);
  });

  testWidgets('ticket remains readable in compact dark mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.franceBlue,
          brightness: Brightness.dark,
        ).copyWith(
          primary: AppColors.franceBlueDark,
          primaryContainer: AppColors.franceBlueContainerDark,
          onPrimaryContainer: AppColors.onFranceBlueContainerDark,
        );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, colorScheme: colorScheme),
        home: const OrderConfirmationPage(order: _deliveryOrder),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('order_confirmation_ticket')),
      findsOneWidget,
    );
    expect(find.text('Pedido realizado correctamente'), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('order_confirmation_content')),
      const Offset(0, -1000),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recibido'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens tracking with the confirmed order identifier', (
    tester,
  ) async {
    final repository = FakeOrdersRepository(
      artificialDelay: Duration.zero,
      seededOrders: <OrderDetail>[
        const OrderDetail(
          id: 'order-123456',
          status: 'CREATED',
          items: <OrderDetailItem>[
            OrderDetailItem(
              productId: 'burger-1',
              productName: 'Hamburguesa clásica',
              quantity: 2,
              unitPrice: 25000,
              lineTotal: 50000,
            ),
          ],
          fulfillmentType: OrderFulfillmentType.delivery,
          totalAmount: 57000,
          currency: 'PYG',
          merchantName: 'Hamburguesas del Centro',
          address: 'GPS -25.300000, -57.660000',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          ordersRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: OrderConfirmationPage(order: _deliveryOrder),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('order_confirmation_tracking_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pedido #order-123456'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_tracking_content')),
      findsOneWidget,
    );
  });
}
