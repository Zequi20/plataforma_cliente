import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_tracking_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

void main() {
  testWidgets('confirmed delivery explains the automatic courier search', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(
              artificialDelay: Duration.zero,
              seededOrders: const <OrderDetail>[
                OrderDetail(
                  id: '4501',
                  status: 'CONFIRMED',
                  version: 1,
                  merchantName: 'Pizza Norte',
                  address: 'Tte. Vera 826',
                  items: <OrderDetailItem>[],
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(home: OrderTrackingPage(orderId: '4501')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Buscando repartidor'), findsWidgets);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('courier_search_card')),
      350,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('courier_search_card')), findsOneWidget);
    expect(
      find.textContaining('La búsqueda continúa automáticamente'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('courier_location_card')), findsNothing);
  });
}
