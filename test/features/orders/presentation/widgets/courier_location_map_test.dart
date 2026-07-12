import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:y4pido_app/features/orders/domain/entities/courier_location.dart';
import 'package:y4pido_app/features/orders/domain/entities/delivery_location.dart';
import 'package:y4pido_app/features/orders/presentation/widgets/courier_location_map.dart';

void main() {
  testWidgets('updates the courier marker when a newer location arrives', (
    tester,
  ) async {
    final firstLocation = _location(latitude: -25.28646, longitude: -57.647);
    final nextLocation = _location(latitude: -25.287, longitude: -57.648);

    await tester.pumpWidget(_TestApp(location: firstLocation));
    await tester.pump();

    expect(find.byKey(const ValueKey('courier_location_map')), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(
      _markerPoint(tester, 'courier_location_marker').latitude,
      firstLocation.latitude,
    );
    expect(
      _markerPoint(tester, 'courier_location_marker').longitude,
      firstLocation.longitude,
    );

    await tester.pumpWidget(_TestApp(location: nextLocation));
    await tester.pump();

    expect(
      _markerPoint(tester, 'courier_location_marker').latitude,
      nextLocation.latitude,
    );
    expect(
      _markerPoint(tester, 'courier_location_marker').longitude,
      nextLocation.longitude,
    );
  });

  testWidgets('shows the user delivery location alongside the courier', (
    tester,
  ) async {
    const userLocation = DeliveryLocation(latitude: -25.29, longitude: -57.65);

    await tester.pumpWidget(
      _TestApp(
        location: _location(latitude: -25.28646, longitude: -57.647),
        userLocation: userLocation,
      ),
    );
    await tester.pump();

    final point = _markerPoint(tester, 'user_location_marker');
    expect(point.latitude, userLocation.latitude);
    expect(point.longitude, userLocation.longitude);
  });
}

LatLng _markerPoint(WidgetTester tester, String key) {
  final markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
  return markerLayer.markers
      .singleWhere((marker) => marker.key == ValueKey(key))
      .point;
}

CourierLocation _location({
  required double latitude,
  required double longitude,
}) {
  return CourierLocation(
    orderId: '4101',
    courierId: '501',
    latitude: latitude,
    longitude: longitude,
    capturedAt: DateTime.utc(2026, 7, 11, 15, 30),
    receivedAt: DateTime.utc(2026, 7, 11, 15, 30, 1),
  );
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.location, this.userLocation});

  final CourierLocation location;
  final DeliveryLocation? userLocation;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: CourierLocationMap(
          location: location,
          userLocation: userLocation,
        ),
      ),
    );
  }
}
