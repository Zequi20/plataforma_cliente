import 'package:flutter/material.dart';

import '../../../orders/presentation/pages/order_tracking_page.dart';
import '../../domain/entities/app_notification.dart';

String? notificationOrderId(AppNotification notification) {
  final orderId = notification.orderId?.trim() ?? '';
  return orderId.isEmpty ? null : orderId;
}

Future<void> openNotificationOrder(
  BuildContext context,
  AppNotification notification,
) {
  final orderId = notificationOrderId(notification);
  if (orderId == null) return Future<void>.value();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => OrderTrackingPage(
        orderId: orderId,
        initialMessageId: notification.messageId,
      ),
    ),
  );
}
