import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notification_presentation_service.dart';

typedef InitialRemoteMessageLoader = Future<RemoteMessage?> Function();

final notificationInteractionProvider = StreamProvider<RemoteMessage>((ref) {
  return remoteNotificationInteractions(
    loadInitialMessage: () {
      if (Firebase.apps.isEmpty) return Future<RemoteMessage?>.value();
      return _loadInitialNotificationInteraction();
    },
    openedMessages: _openedNotificationInteractions(),
    onInitialMessageError: (error, _) {
      debugPrint('Unable to read the notification that opened the app: $error');
    },
  );
});

Future<RemoteMessage?> _loadInitialNotificationInteraction() async {
  final remoteMessage = await FirebaseMessaging.instance.getInitialMessage();
  if (remoteMessage != null) return remoteMessage;
  return NotificationPresentationService.initialInteraction();
}

Stream<RemoteMessage> _openedNotificationInteractions() {
  return Stream<RemoteMessage>.multi((controller) {
    final remoteSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      controller.addSync,
      onError: controller.addErrorSync,
    );
    final localSubscription = NotificationPresentationService.interactions
        .listen(controller.addSync, onError: controller.addErrorSync);
    controller.onCancel = () async {
      await remoteSubscription.cancel();
      await localSubscription.cancel();
    };
  });
}

Stream<RemoteMessage> remoteNotificationInteractions({
  required InitialRemoteMessageLoader loadInitialMessage,
  required Stream<RemoteMessage> openedMessages,
  void Function(Object error, StackTrace stackTrace)? onInitialMessageError,
}) {
  return Stream<RemoteMessage>.multi((controller) {
    var initialMessageLoaded = false;
    var openedMessagesClosed = false;

    void closeWhenFinished() {
      if (initialMessageLoaded && openedMessagesClosed) {
        controller.close();
      }
    }

    final openedMessagesSubscription = openedMessages.listen(
      controller.addSync,
      onError: controller.addErrorSync,
      onDone: () {
        openedMessagesClosed = true;
        closeWhenFinished();
      },
    );
    controller.onCancel = () {
      unawaited(openedMessagesSubscription.cancel());
    };

    unawaited(() async {
      try {
        final initialMessage = await loadInitialMessage();
        if (initialMessage != null) {
          controller.add(initialMessage);
        }
      } catch (error, stackTrace) {
        onInitialMessageError?.call(error, stackTrace);
      } finally {
        initialMessageLoaded = true;
        closeWhenFinished();
      }
    }());
  });
}
