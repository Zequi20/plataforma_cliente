import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/notifications/data/remote_notification_interaction_source.dart';

void main() {
  test(
    'emits the cold-start notification before background interactions',
    () async {
      const initialMessage = RemoteMessage(messageId: 'initial');
      const backgroundMessage = RemoteMessage(messageId: 'background');
      final openedMessages = StreamController<RemoteMessage>();
      addTearDown(openedMessages.close);

      final resultFuture = remoteNotificationInteractions(
        loadInitialMessage: () async => initialMessage,
        openedMessages: openedMessages.stream,
      ).take(2).toList();

      await Future<void>.delayed(Duration.zero);
      openedMessages.add(backgroundMessage);

      expect(await resultFuture, <RemoteMessage>[
        initialMessage,
        backgroundMessage,
      ]);
    },
  );

  test('keeps listening when reading the initial notification fails', () async {
    const backgroundMessage = RemoteMessage(messageId: 'background');
    final openedMessages = StreamController<RemoteMessage>();
    addTearDown(openedMessages.close);
    Object? reportedError;

    final resultFuture = remoteNotificationInteractions(
      loadInitialMessage: () => Future<RemoteMessage?>.error(
        StateError('initial message unavailable'),
      ),
      openedMessages: openedMessages.stream,
      onInitialMessageError: (error, _) => reportedError = error,
    ).first;

    await Future<void>.delayed(Duration.zero);
    openedMessages.add(backgroundMessage);

    expect(await resultFuture, backgroundMessage);
    expect(reportedError, isA<StateError>());
  });

  test(
    'subscribes to background interactions while initial load is pending',
    () async {
      const backgroundMessage = RemoteMessage(messageId: 'background');
      final initialMessage = Completer<RemoteMessage?>();
      final openedMessages = StreamController<RemoteMessage>.broadcast();
      addTearDown(openedMessages.close);
      final interactions = StreamIterator(
        remoteNotificationInteractions(
          loadInitialMessage: () => initialMessage.future,
          openedMessages: openedMessages.stream,
        ),
      );
      addTearDown(interactions.cancel);

      final nextInteraction = interactions.moveNext();
      await Future<void>.delayed(Duration.zero);
      openedMessages.add(backgroundMessage);

      expect(await nextInteraction, isTrue);
      expect(interactions.current, backgroundMessage);
      initialMessage.complete(null);
    },
  );
}
