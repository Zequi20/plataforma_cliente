import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/app_notification.dart';

final notificationNavigationProvider =
    NotifierProvider<NotificationNavigationViewModel, AppNotification?>(
      NotificationNavigationViewModel.new,
    );

class NotificationNavigationViewModel extends Notifier<AppNotification?> {
  final Set<String> _handledNotificationIds = <String>{};

  @override
  AppNotification? build() => null;

  void request(AppNotification notification) {
    if (!_handledNotificationIds.add(notification.id)) return;
    state = notification;
  }

  AppNotification? take() {
    final notification = state;
    state = null;
    return notification;
  }

  void clear() {
    _handledNotificationIds.clear();
    state = null;
  }
}
