import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';

void main() {
  group('order fulfillment presentation', () {
    test('uses natural Spanish labels without changing API values', () {
      expect(OrderFulfillmentType.delivery.label, 'Entrega a domicilio');
      expect(OrderFulfillmentType.pickup.label, 'Retiro en local');

      expect(OrderFulfillmentType.delivery.apiValue, 'DELIVERY');
      expect(OrderFulfillmentType.pickup.apiValue, 'PICKUP');
    });

    test('accepts backend pickup variants without exposing them', () {
      expect(
        orderFulfillmentTypeFromRaw('PICK_UP'),
        OrderFulfillmentType.pickup,
      );
      expect(
        orderFulfillmentTypeFromRaw('pick-up'),
        OrderFulfillmentType.pickup,
      );
    });
  });
}
