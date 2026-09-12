import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/operational_message_error_mapper.dart';
import '../../domain/entities/operational_message.dart';
import '../../domain/repositories/orders_repository.dart';
import 'orders_viewmodel.dart';

final operationalMessagesViewModelProvider =
    AsyncNotifierProvider.family<
      OperationalMessagesViewModel,
      OperationalMessagesState,
      String
    >(OperationalMessagesViewModel.new);

enum OperationalMessagesLoadStatus { loading, loaded, empty, error }

enum OperationalMessageSendStatus { idle, sending, success, error }

@immutable
class OperationalMessagesState {
  const OperationalMessagesState({
    required this.messages,
    required this.loadStatus,
    required this.sendStatus,
    this.nextCursor,
    this.failure,
    this.isLoadingMore = false,
  });

  const OperationalMessagesState.loading()
    : messages = const <OperationalMessage>[],
      loadStatus = OperationalMessagesLoadStatus.loading,
      sendStatus = OperationalMessageSendStatus.idle,
      nextCursor = null,
      failure = null,
      isLoadingMore = false;

  final List<OperationalMessage> messages;
  final OperationalMessagesLoadStatus loadStatus;
  final OperationalMessageSendStatus sendStatus;
  final String? nextCursor;
  final OperationalMessageException? failure;
  final bool isLoadingMore;

  bool get isLoading => loadStatus == OperationalMessagesLoadStatus.loading;

  bool get isEmpty =>
      loadStatus == OperationalMessagesLoadStatus.empty && messages.isEmpty;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  OperationalMessagesState copyWith({
    List<OperationalMessage>? messages,
    OperationalMessagesLoadStatus? loadStatus,
    OperationalMessageSendStatus? sendStatus,
    Object? nextCursor = _noValue,
    Object? failure = _noValue,
    bool? isLoadingMore,
  }) {
    return OperationalMessagesState(
      messages: messages ?? this.messages,
      loadStatus: loadStatus ?? this.loadStatus,
      sendStatus: sendStatus ?? this.sendStatus,
      nextCursor: identical(nextCursor, _noValue)
          ? this.nextCursor
          : nextCursor as String?,
      failure: identical(failure, _noValue)
          ? this.failure
          : failure as OperationalMessageException?,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

const Object _noValue = Object();

class OperationalMessagesViewModel
    extends FamilyAsyncNotifier<OperationalMessagesState, String> {
  final Set<String> _readMessageIds = <String>{};

  @override
  Future<OperationalMessagesState> build(String orderId) async {
    final normalizedOrderId = orderId.trim();
    if (normalizedOrderId.isEmpty) {
      return const OperationalMessagesState(
        messages: <OperationalMessage>[],
        loadStatus: OperationalMessagesLoadStatus.error,
        sendStatus: OperationalMessageSendStatus.idle,
        failure: OperationalMessageException(
          'No se pudo identificar el pedido.',
          failure: OperationalMessageFailure.validation,
        ),
      );
    }

    try {
      final page = await ref
          .read(ordersRepositoryProvider)
          .listOperationalMessages(orderId: normalizedOrderId);
      return _stateFromPage(page);
    } catch (error) {
      return OperationalMessagesState(
        messages: const <OperationalMessage>[],
        loadStatus: OperationalMessagesLoadStatus.error,
        sendStatus: OperationalMessageSendStatus.idle,
        failure: operationalMessageExceptionFrom(error),
      );
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(await build(arg));
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    final cursor = current?.nextCursor;
    if (current == null || current.isLoadingMore || cursor == null) return;

    state = AsyncData(current.copyWith(isLoadingMore: true, failure: null));
    try {
      final page = await ref
          .read(ordersRepositoryProvider)
          .listOperationalMessages(orderId: arg, cursor: cursor);
      final messages = _mergeMessages(current.messages, page.messages);
      state = AsyncData(
        current.copyWith(
          messages: messages,
          loadStatus: messages.isEmpty
              ? OperationalMessagesLoadStatus.empty
              : OperationalMessagesLoadStatus.loaded,
          nextCursor: page.nextCursor,
          failure: null,
          isLoadingMore: false,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(
          failure: operationalMessageExceptionFrom(error),
          isLoadingMore: false,
        ),
      );
    }
  }

  Future<void> send({
    required OperationalMessageType type,
    String? text,
  }) async {
    final current =
        state.valueOrNull ?? const OperationalMessagesState.loading();
    state = AsyncData(
      current.copyWith(
        sendStatus: OperationalMessageSendStatus.sending,
        failure: null,
      ),
    );

    try {
      final message = await ref
          .read(ordersRepositoryProvider)
          .sendOperationalMessage(orderId: arg, type: type, text: text);
      final messages = _mergeMessages(current.messages, <OperationalMessage>[
        message,
      ]);
      state = AsyncData(
        current.copyWith(
          messages: messages,
          loadStatus: messages.isEmpty
              ? OperationalMessagesLoadStatus.empty
              : OperationalMessagesLoadStatus.loaded,
          sendStatus: OperationalMessageSendStatus.success,
          failure: null,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(
          sendStatus: OperationalMessageSendStatus.error,
          failure: operationalMessageExceptionFrom(error),
        ),
      );
    }
  }

  void clearSendResult() {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        sendStatus: OperationalMessageSendStatus.idle,
        failure: null,
      ),
    );
  }

  void markAsRead(String messageId) {
    final normalizedId = messageId.trim();
    if (normalizedId.isEmpty) return;
    _readMessageIds.add(normalizedId);
    final current = state.valueOrNull;
    if (current == null) return;
    final messages = current.messages
        .map(
          (message) => message.id == normalizedId
              ? message.copyWith(isRead: true)
              : message,
        )
        .toList(growable: false);
    state = AsyncData(current.copyWith(messages: messages));
  }

  void markAllAsRead() {
    final current = state.valueOrNull;
    if (current == null) return;
    _readMessageIds.addAll(current.messages.map((message) => message.id));
    final messages = current.messages
        .map(
          (message) =>
              message.isRead ? message : message.copyWith(isRead: true),
        )
        .toList(growable: false);
    state = AsyncData(current.copyWith(messages: messages));
  }

  OperationalMessagesState _stateFromPage(OperationalMessagePage page) {
    final messages = _mergeMessages(
      const <OperationalMessage>[],
      page.messages,
    );
    return OperationalMessagesState(
      messages: messages,
      loadStatus: messages.isEmpty
          ? OperationalMessagesLoadStatus.empty
          : OperationalMessagesLoadStatus.loaded,
      sendStatus: OperationalMessageSendStatus.idle,
      nextCursor: page.nextCursor,
    );
  }

  List<OperationalMessage> _mergeMessages(
    Iterable<OperationalMessage> current,
    Iterable<OperationalMessage> incoming,
  ) {
    final byId = <String, OperationalMessage>{
      for (final message in current) message.id: message,
    };
    for (final message in incoming) {
      final previous = byId[message.id];
      byId[message.id] =
          previous?.isRead == true || _readMessageIds.contains(message.id)
          ? message.copyWith(isRead: true)
          : message;
    }
    final messages = byId.values.toList(growable: false)
      ..sort((a, b) {
        final byDate = a.createdAt.compareTo(b.createdAt);
        return byDate == 0 ? a.id.compareTo(b.id) : byDate;
      });
    return List<OperationalMessage>.unmodifiable(messages);
  }
}
