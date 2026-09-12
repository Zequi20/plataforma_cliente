import 'package:flutter/foundation.dart';

@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.receivedAt,
    this.source,
    this.orderId,
    this.messageId,
    this.previousEstimatedDeliveryAt,
    this.estimatedDeliveryAt,
    this.isRead = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime receivedAt;
  final String? source;
  final String? orderId;
  final String? messageId;
  final DateTime? previousEstimatedDeliveryAt;
  final DateTime? estimatedDeliveryAt;
  final bool isRead;

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      receivedAt: receivedAt,
      source: source,
      orderId: orderId,
      messageId: messageId,
      previousEstimatedDeliveryAt: previousEstimatedDeliveryAt,
      estimatedDeliveryAt: estimatedDeliveryAt,
      isRead: isRead ?? this.isRead,
    );
  }
}
