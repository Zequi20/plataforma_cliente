import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/courier_location.dart';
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
