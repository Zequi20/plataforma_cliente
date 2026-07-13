import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/custom_delivery_request.dart';

void main() {
  const request = CustomDeliveryRequest(
    origin: CustomDeliveryLocation(
      label: 'Negocio X',
      address: 'Av. España 123',
      latitude: -25.2822,
      longitude: -57.6351,
    ),
    productDescription: 'Una estufa negra',
    destination: CustomDeliveryLocation(
      address: 'Tte. Fariña 456',
      latitude: -25.29,
      longitude: -57.62,
    ),
    contactPhone: '+595981123456',
  );

  test('serializes the API custom delivery contract', () {
    final json = request.toJson();

    expect(json['productDescription'], 'Una estufa negra');
    expect(json['contactPhone'], '+595981123456');
    expect((json['origin']! as Map<String, Object?>)['label'], 'Negocio X');
    expect((json['destination']! as Map<String, Object?>)['latitude'], -25.29);
  });

  test('fake repository creates a pending custom order', () async {
    final repository = FakeOrdersRepository(artificialDelay: Duration.zero);

    final result = await repository.createCustomOrder(request: request);
    final detail = await repository.getOrderDetail(orderId: result.orderId!);

    expect(result.priceStatus, 'PENDING');
    expect(result.estimatedDeliveryCost, 12000);
    expect(detail.isCustom, isTrue);
    expect(detail.customRequest?.productDescription, 'Una estufa negra');
  });
}
