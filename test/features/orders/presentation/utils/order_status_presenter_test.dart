import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/presentation/utils/order_status_presenter.dart';

void main() {
  group('OrderStatusPresenter', () {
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
      expect(OrderStatusPresenter.label('PENDING'), equals('Pendiente'));
      expect(OrderStatusPresenter.timelineIndex('PENDING'), equals(0));
    });

    test('maps placed variant to CREATED for tracking timeline', () {
      expect(OrderStatusPresenter.normalize('placed'), equals('CREATED'));
      expect(OrderStatusPresenter.label('placed'), equals('Creado'));
      expect(OrderStatusPresenter.timelineIndex('placed'), equals(0));
    });
  });
}
