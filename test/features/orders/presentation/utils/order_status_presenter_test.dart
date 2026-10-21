import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/presentation/utils/order_status_presenter.dart';

void main() {
  group('OrderStatusPresenter', () {
    test('presents a service order without pickup or courier wording', () {
      const pickup = OrderFulfillmentType.pickup;
      expect(
        OrderStatusPresenter.timelineStatusesFor(pickup, isService: true)
            .map(
              (status) => OrderStatusPresenter.label(
                status,
                fulfillmentType: pickup,
                isService: true,
              ),
            )
            .toList(),
        <String>['Recibido', 'Confirmado', 'Realizado'],
      );
      expect(
        OrderStatusPresenter.label(
          'DELIVERED',
          fulfillmentType: pickup,
          isService: true,
        ),
        'Realizado',
      );
      final confirmed = OrderStatusPresenter.presentation(
        'CONFIRMED',
        fulfillmentType: pickup,
        isService: true,
      );
      expect(confirmed.message, contains('acordar el día y la hora'));
      expect(
        orderModalityLabel(
          pickup,
          isServiceOrder: true,
          atCustomerAddress: true,
        ),
        'Servicio a domicilio',
      );
    });

    test('allows customer cancellation only before confirmation', () {
      expect(OrderStatusPresenter.canCancel('PLACED'), isTrue);
      expect(OrderStatusPresenter.canCancel('pending'), isTrue);
      expect(OrderStatusPresenter.canCancel('CONFIRMED'), isFalse);
      expect(OrderStatusPresenter.canCancel('ASSIGNED'), isFalse);
      expect(OrderStatusPresenter.canCancel('DELIVERED'), isFalse);
      expect(OrderStatusPresenter.canCancel('CANCELED'), isFalse);
    });

    test('maps PICKED_UP to IN_TRANSIT for tracking timeline', () {
      expect(OrderStatusPresenter.normalize('PICKED_UP'), equals('IN_TRANSIT'));
      expect(OrderStatusPresenter.label('PICKED_UP'), equals('En camino'));
      expect(
        OrderStatusPresenter.timelineIndex('PICKED_UP'),
        equals(OrderStatusPresenter.timelineStatuses.indexOf('IN_TRANSIT')),
      );
    });

    test('maps PICKEDUP variant to IN_TRANSIT', () {
      expect(OrderStatusPresenter.normalize('pickedup'), equals('IN_TRANSIT'));
      expect(OrderStatusPresenter.label('pickedup'), equals('En camino'));
    });

    test('localizes PENDING and places it at the first timeline step', () {
      expect(OrderStatusPresenter.normalize('PENDING'), equals('PENDING'));
      expect(OrderStatusPresenter.label('PENDING'), equals('Recibido'));
      expect(OrderStatusPresenter.timelineIndex('PENDING'), equals(0));
    });

    test('maps placed variant to CREATED for tracking timeline', () {
      expect(OrderStatusPresenter.normalize('placed'), equals('CREATED'));
      expect(OrderStatusPresenter.label('placed'), equals('Recibido'));
      expect(OrderStatusPresenter.timelineIndex('placed'), equals(0));
    });

    test('maps processing variants to natural preparation copy', () {
      for (final status in const <String>[
        'IN_PROGRESS',
        'PROCESSING',
        'BEING_PREPARED',
      ]) {
        expect(OrderStatusPresenter.normalize(status), equals('PREPARING'));
        expect(OrderStatusPresenter.label(status), equals('En preparación'));
        expect(
          OrderStatusPresenter.timelineIndex(status),
          equals(OrderStatusPresenter.timelineStatuses.indexOf('CONFIRMED')),
        );
      }
    });

    test('keeps the ready-for-pickup alias distinct from confirmation', () {
      expect(
        OrderStatusPresenter.label(
          'READY_FOR_PICKUP',
          fulfillmentType: OrderFulfillmentType.pickup,
        ),
        equals('Listo para retirar'),
      );
    });

    test('allows adding items only for early order states', () {
      expect(OrderStatusPresenter.canAddItems('PENDING'), isTrue);
      expect(OrderStatusPresenter.canAddItems('CREATED'), isTrue);
      expect(OrderStatusPresenter.canAddItems('CONFIRMED'), isTrue);
      expect(OrderStatusPresenter.canAddItems('ASSIGNED'), isFalse);
      expect(OrderStatusPresenter.canAddItems('IN_TRANSIT'), isFalse);
      expect(OrderStatusPresenter.canAddItems('DELIVERED'), isFalse);
      expect(OrderStatusPresenter.canAddItems('CANCELLED'), isFalse);
    });

    test('uses shorter timeline for pickup orders', () {
      expect(
        OrderStatusPresenter.timelineStatusesFor(OrderFulfillmentType.pickup),
        equals(const <String>['CREATED', 'CONFIRMED', 'DELIVERED']),
      );
      expect(
        OrderStatusPresenter.timelineIndex(
          'DELIVERED',
          fulfillmentType: OrderFulfillmentType.pickup,
        ),
        equals(2),
      );
      expect(
        OrderStatusPresenter.timelineIndex(
          'ASSIGNED',
          fulfillmentType: OrderFulfillmentType.pickup,
        ),
        equals(1),
      );
    });

    test('uses natural customer copy for every real backend status', () {
      const expected = <String, (String, String)>{
        'PLACED': ('Recibido', '¡Recibimos tu pedido!'),
        'CONFIRMED': ('Buscando repartidor', '¡Tu pedido fue confirmado!'),
        'IN_PROGRESS': ('En preparación', 'Tu pedido está en preparación'),
        'ASSIGNED': ('Repartidor asignado', '¡Tu pedido ya tiene repartidor!'),
        'PICKED_UP': ('En camino', '¡Tu pedido está en camino!'),
        'DELIVERED': ('Entregado', '¡Pedido entregado!'),
        'CANCELED': ('Cancelado', 'Tu pedido fue cancelado'),
      };

      for (final entry in expected.entries) {
        final presentation = OrderStatusPresenter.presentation(entry.key);
        expect(presentation.label, entry.value.$1);
        expect(presentation.title, entry.value.$2);
        expect(
          '${presentation.title} ${presentation.message}',
          isNot(contains(entry.key)),
        );
      }
    });

    test('distinguishes courier search from an accepted assignment', () {
      expect(OrderStatusPresenter.isSearchingCourier('CONFIRMED'), isTrue);
      expect(OrderStatusPresenter.canTrackCourier('CONFIRMED'), isFalse);
      expect(OrderStatusPresenter.canTrackCourier('ASSIGNED'), isTrue);
      expect(
        OrderStatusPresenter.presentation(
          'CONFIRMED',
          fulfillmentType: OrderFulfillmentType.pickup,
        ).label,
        'En preparación',
      );
    });

    test('uses safe copy for an unknown status', () {
      final presentation = OrderStatusPresenter.presentation(
        'WAITING_FOR_DRONE',
      );

      expect(presentation.label, 'Con novedades');
      expect(presentation.title, 'Hay novedades sobre tu pedido');
      expect(
        '${presentation.title} ${presentation.message}',
        isNot(contains('WAITING_FOR_DRONE')),
      );
    });

    test('distinguishes delivery from pickup completion', () {
      final delivered = OrderStatusPresenter.presentation(
        'DELIVERED',
        fulfillmentType: OrderFulfillmentType.delivery,
      );
      final pickedUp = OrderStatusPresenter.presentation(
        'DELIVERED',
        fulfillmentType: OrderFulfillmentType.pickup,
      );

      expect(delivered.label, 'Entregado');
      expect(pickedUp.label, 'Retirado');
      expect(pickedUp.message, contains('retirado'));
      expect(pickedUp.message, isNot(contains('repartidor')));
    });
  });
}
