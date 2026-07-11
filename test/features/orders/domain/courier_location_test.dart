import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/courier_location.dart';

void main() {
  test('parses the courier location REST and realtime payload', () {
    final location = courierLocationFromJson(<String, Object>{
      'orderId': '4101',
      'courierId': 501,
      'latitude': -25.28646,
      'longitude': -57.647,
      'accuracyMeters': 8.4,
      'heading': 145.2,
      'speedMetersPerSecond': 6.1,
      'capturedAt': '2026-07-11T15:30:00.000Z',
      'receivedAt': '2026-07-11T15:30:01.120Z',
    });

    expect(location, isNotNull);
    expect(location!.orderId, '4101');
    expect(location.courierId, '501');
    expect(location.latitude, -25.28646);
    expect(location.longitude, -57.647);
    expect(location.accuracyMeters, 8.4);
    expect(location.heading, 145.2);
    expect(location.speedMetersPerSecond, 6.1);
    expect(location.capturedAt.toUtc(), DateTime.utc(2026, 7, 11, 15, 30));
  });

  test('rejects invalid coordinates', () {
    final location = courierLocationFromJson(<String, Object>{
      'orderId': '4101',
      'courierId': 501,
      'latitude': 120,
      'longitude': -57.647,
      'capturedAt': '2026-07-11T15:30:00.000Z',
      'receivedAt': '2026-07-11T15:30:01.120Z',
    });

    expect(location, isNull);
  });
}
