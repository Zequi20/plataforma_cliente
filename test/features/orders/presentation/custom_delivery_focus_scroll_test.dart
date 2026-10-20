import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/location/device_location_service.dart';
import 'package:y4pido_app/core/location/location_geocoding_service.dart';
import 'package:y4pido_app/features/orders/presentation/pages/custom_delivery_page.dart';

class _TestLocationService implements DeviceLocationService {
  const _TestLocationService();

  @override
  Future<DeviceLocationResult> getCurrentLocation() async {
    return DeviceLocationResult(
      latitude: -25.3,
      longitude: -57.66,
      capturedAt: DateTime(2026),
    );
  }
}

class _NoAddressGeocodingService implements LocationGeocodingService {
  const _NoAddressGeocodingService();

  @override
  Future<String?> addressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    return null;
  }

  @override
  Future<GeocodedCoordinates?> coordinatesFromAddress(String address) async {
    return null;
  }
}

void main() {
  testWidgets('custom-order flow reveals one section at a time', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
            child: child!,
          ),
          home: const CustomDeliveryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final formList = find.descendant(
      of: find.byType(Form),
      matching: find.byType(ListView),
    );
    final formScrollable = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          widget.axisDirection == AxisDirection.down &&
          widget.physics is AlwaysScrollableScrollPhysics,
    );
    expect(formList, findsOneWidget);
    expect(formScrollable, findsOneWidget);

    expect(find.byKey(const ValueKey('custom_origin_name')), findsOneWidget);
    expect(find.byKey(const ValueKey('custom_origin_address')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('custom_origin_map_preview')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('custom_destination_address')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('custom_product_description')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('custom_contact_phone')), findsNothing);
    expect(find.byKey(const ValueKey('custom_notes')), findsNothing);
    expect(
      find.byKey(const ValueKey('submit_custom_delivery')),
      findsOneWidget,
    );
    // F04: the delivery estimate is shown before requesting, not after.
    expect(
      find.textContaining('te mostramos un estimado antes de solicitar'),
      findsOneWidget,
    );
  });

  testWidgets('confirmed location is compact and keeps coordinate fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceLocationServiceProvider.overrideWithValue(
            const _TestLocationService(),
          ),
          locationGeocodingServiceProvider.overrideWithValue(
            const _NoAddressGeocodingService(),
          ),
        ],
        child: const MaterialApp(home: CustomDeliveryPage()),
      ),
    );
    await tester.pumpAndSettle();

    final useCurrentLocation = find.byKey(
      const ValueKey('custom_origin_current_location'),
    );
    await tester.ensureVisible(useCurrentLocation);
    tester.widget<TextButton>(useCurrentLocation).onPressed?.call();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm_selected_location')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('confirmed_location_summary')),
      findsOneWidget,
    );
    expect(find.text('Ubicación seleccionada en el mapa'), findsOneWidget);
    expect(find.text('Coordenadas: -25.30000, -57.66000'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('custom_origin_map_preview')),
      findsNothing,
    );

    final editLocation = find.byKey(const ValueKey('confirmed_location_edit'));
    await tester.ensureVisible(editLocation);
    tester.widget<TextButton>(editLocation).onPressed?.call();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('confirmed_location_summary')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('custom_origin_address')), findsOneWidget);
  });
}
