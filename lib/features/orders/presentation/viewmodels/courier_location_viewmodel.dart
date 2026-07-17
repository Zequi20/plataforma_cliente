import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/device_location_service.dart';
import '../../domain/entities/courier_location.dart';
import '../../domain/entities/delivery_location.dart';
import 'orders_viewmodel.dart';

final courierLocationProvider = FutureProvider.autoDispose
    .family<CourierLocation?, String>((ref, orderId) {
      return ref
          .read(ordersRepositoryProvider)
          .getCourierLocation(orderId: orderId);
    });

final realtimeCourierLocationProvider = StateProvider.autoDispose
    .family<CourierLocation?, String>((ref, orderId) {
      return null;
    });

final orderTrackingUserLocationProvider = FutureProvider.autoDispose
    .family<DeliveryLocation, String>((ref, orderId) async {
      final location = await ref
          .watch(deviceLocationServiceProvider)
          .getCurrentLocation();
      return DeliveryLocation(
        latitude: location.latitude,
        longitude: location.longitude,
        accuracyMeters: location.accuracyMeters,
        capturedAt: location.capturedAt,
        source: DeliveryLocationSource.gps,
      );
    });
