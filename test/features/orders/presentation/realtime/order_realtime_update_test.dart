import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_summary.dart';
import 'package:y4pido_app/features/orders/presentation/realtime/order_realtime_update.dart';

void main() {
  group('OrderRealtimeUpdate', () {
    test('lee el snapshot canonico emitido por orders-svc', () {
      final update = orderRealtimeUpdateFromPayload(<String, Object?>{
        'id': 42,
        'status': 'ASSIGNED',
        'version': 3,
        'updatedAt': '2026-09-02T14:30:00Z',
        'estimatedDeliveryAt': '2026-09-02T15:15:00Z',
        'snapshot': <String, Object?>{
          'order': <String, Object?>{'id': 42, 'status': 'ASSIGNED'},
        },
      });

      expect(update?.orderId, '42');
      expect(update?.status, 'ASSIGNED');
      expect(update?.version, 3);
      expect(update?.updatedAt, DateTime.utc(2026, 9, 2, 14, 30));
      expect(update?.estimatedDeliveryAt, DateTime.utc(2026, 9, 2, 15, 15));
    });

    test('tolera wrappers y nombres de campos alternativos', () {
      final payload = <String, Object?>{
        'data': <String, Object?>{
          'payload': <String, Object?>{
            'order_id': ' custom-7 ',
            'to_status': 'PICKED_UP',
            'orderVersion': '8',
            'changed_at': '2026-09-02T15:00:00-03:00',
          },
        },
      };

      final update = orderRealtimeUpdateFromPayload(payload);

      expect(update?.orderId, 'custom-7');
      expect(update?.status, 'PICKED_UP');
      expect(update?.version, 8);
      expect(orderIdsFromRealtimePayload(payload), <String>{'custom-7'});
    });

    test(
      'ignora eventos fuera de orden y conserva datos de eventos parciales',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(orderRealtimeUpdatesProvider.notifier);

        notifier.apply(
          OrderRealtimeUpdate(
            orderId: '15',
            status: 'ASSIGNED',
            version: 4,
            updatedAt: DateTime.utc(2026, 9, 2, 13),
          ),
        );
        notifier.apply(
          OrderRealtimeUpdate(
            orderId: '15',
            status: 'CONFIRMED',
            version: 3,
            updatedAt: DateTime.utc(2026, 9, 2, 12),
          ),
        );
        notifier.apply(const OrderRealtimeUpdate(orderId: '15', version: 5));

        final update = container.read(orderRealtimeUpdatesProvider)['15'];
        expect(update?.status, 'ASSIGNED');
        expect(update?.version, 5);
      },
    );

    test(
      'actualiza de inmediato resumen y detalle con una version mas nueva',
      () {
        final update = OrderRealtimeUpdate(
          orderId: '21',
          status: 'PICKED_UP',
          version: 6,
          updatedAt: DateTime.utc(2026, 9, 2, 16),
        );
        const summary = OrderSummary(
          id: '21',
          status: 'ASSIGNED',
          itemsCount: 1,
          version: 5,
        );
        const detail = OrderDetail(
          id: '21',
          status: 'ASSIGNED',
          items: <OrderDetailItem>[],
          version: 5,
        );

        expect(
          orderSummaryWithRealtimeUpdate(summary, update).status,
          'PICKED_UP',
        );
        expect(
          orderDetailWithRealtimeUpdate(detail, update).status,
          'PICKED_UP',
        );
      },
    );

    test('REST prevalece cuando ya tiene una version posterior', () {
      const summary = OrderSummary(
        id: '30',
        status: 'DELIVERED',
        itemsCount: 1,
        version: 10,
      );
      const staleUpdate = OrderRealtimeUpdate(
        orderId: '30',
        status: 'PICKED_UP',
        version: 9,
      );

      expect(
        orderSummaryWithRealtimeUpdate(summary, staleUpdate).status,
        'DELIVERED',
      );
    });

    test('actualiza la estimacion aunque el evento no cambie el estado', () {
      final estimatedDeliveryAt = DateTime.utc(2026, 9, 2, 17, 45);
      final update = OrderRealtimeUpdate(
        orderId: '31',
        version: 11,
        estimatedDeliveryAt: estimatedDeliveryAt,
      );
      const summary = OrderSummary(
        id: '31',
        status: 'ASSIGNED',
        itemsCount: 1,
        version: 10,
      );
      const detail = OrderDetail(
        id: '31',
        status: 'ASSIGNED',
        items: <OrderDetailItem>[],
        version: 10,
      );

      expect(
        orderSummaryWithRealtimeUpdate(summary, update).estimatedDeliveryAt,
        estimatedDeliveryAt,
      );
      expect(
        orderDetailWithRealtimeUpdate(detail, update).estimatedDeliveryAt,
        estimatedDeliveryAt,
      );
    });
  });
}
