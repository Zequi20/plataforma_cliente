import 'package:flutter/foundation.dart';

/// Messages that a courier can send to the customer without opening a reply
/// channel. The values intentionally mirror the orders-svc enum.
enum OperationalMessageType {
  arriving,
  addressNotFound,
  trafficDelay,
  deliveryIssue,
  other,
}

extension OperationalMessageTypeX on OperationalMessageType {
  String get apiValue {
    switch (this) {
      case OperationalMessageType.arriving:
        return 'ARRIVING';
      case OperationalMessageType.addressNotFound:
        return 'ADDRESS_NOT_FOUND';
      case OperationalMessageType.trafficDelay:
        return 'TRAFFIC_DELAY';
      case OperationalMessageType.deliveryIssue:
        return 'DELIVERY_ISSUE';
      case OperationalMessageType.other:
        return 'OTHER';
    }
  }

  String get label {
    switch (this) {
      case OperationalMessageType.arriving:
        return 'Estoy llegando.';
      case OperationalMessageType.addressNotFound:
        return 'No encuentro la dirección.';
      case OperationalMessageType.trafficDelay:
        return 'Hay mucho tráfico, voy a demorarme.';
      case OperationalMessageType.deliveryIssue:
        return 'Tengo un inconveniente con la entrega.';
      case OperationalMessageType.other:
        return 'Otro mensaje';
    }
  }

  String? get predefinedText {
    return this == OperationalMessageType.other ? null : label;
  }

  bool get requiresText => this == OperationalMessageType.other;
}

OperationalMessageType? operationalMessageTypeFromApi(Object? raw) {
  final normalized = raw?.toString().trim().toUpperCase();
  switch (normalized) {
    case 'ARRIVING':
      return OperationalMessageType.arriving;
    case 'ADDRESS_NOT_FOUND':
      return OperationalMessageType.addressNotFound;
    case 'TRAFFIC_DELAY':
      return OperationalMessageType.trafficDelay;
    case 'DELIVERY_ISSUE':
      return OperationalMessageType.deliveryIssue;
    case 'OTHER':
      return OperationalMessageType.other;
    default:
      return null;
  }
}

@immutable
class OperationalMessage {
  const OperationalMessage({
    required this.id,
    required this.orderId,
    required this.senderId,
    required this.courierId,
    required this.type,
    required this.text,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final String orderId;
  final String senderId;
  final String courierId;
  final OperationalMessageType type;
  final String text;
  final DateTime createdAt;

  /// Read state is local UI state. The first backend version does not expose
  /// a read receipt for the customer.
  final bool isRead;

  bool get isCustom => type == OperationalMessageType.other;

  String get typeLabel => type.label;

  OperationalMessage copyWith({bool? isRead}) {
    return OperationalMessage(
      id: id,
      orderId: orderId,
      senderId: senderId,
      courierId: courierId,
      type: type,
      text: text,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  factory OperationalMessage.fromJson(Map<String, dynamic> json) {
    final id = _readRequiredText(json, const ['id', 'messageId', 'message_id']);
    final orderId = _readRequiredText(json, const ['orderId', 'order_id']);
    final senderId = _readRequiredText(json, const ['senderId', 'sender_id']);
    final courierId = _readRequiredText(json, const [
      'courierId',
      'courier_id',
    ]);
    final type = operationalMessageTypeFromApi(
      json['type'] ?? json['messageType'] ?? json['message_type'],
    );
    final text = _readRequiredText(json, const ['text', 'message', 'body']);
    final createdAtText = _readRequiredText(json, const [
      'createdAt',
      'created_at',
    ]);
    final createdAt = createdAtText == null
        ? null
        : DateTime.tryParse(createdAtText);

    if (id == null ||
        orderId == null ||
        senderId == null ||
        courierId == null ||
        type == null ||
        text == null ||
        createdAt == null) {
      throw const FormatException('Invalid operational message payload.');
    }

    return OperationalMessage(
      id: id,
      orderId: orderId,
      senderId: senderId,
      courierId: courierId,
      type: type,
      text: text,
      createdAt: createdAt.toUtc(),
      isRead: json['isRead'] == true || json['is_read'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'orderId': orderId,
      'senderId': senderId,
      'courierId': courierId,
      'type': type.apiValue,
      'text': text,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'isRead': isRead,
    };
  }
}

@immutable
class OperationalMessagePage {
  const OperationalMessagePage({required this.messages, this.nextCursor});

  final List<OperationalMessage> messages;
  final String? nextCursor;

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  factory OperationalMessagePage.fromJson(Object? payload) {
    final map = _asMap(payload);
    final rawMessages = map == null
        ? _asList(payload)
        : _asList(map['data'] ?? map['messages'] ?? map['items']);
    if (rawMessages == null) {
      throw const FormatException('Invalid operational messages response.');
    }

    final messages = <OperationalMessage>[];
    for (final value in rawMessages) {
      final messageMap = _asMap(value);
      if (messageMap == null) continue;
      messages.add(OperationalMessage.fromJson(messageMap));
    }

    final cursorValue =
        map?['cursor'] ?? map?['nextCursor'] ?? map?['next_cursor'];
    final cursor = cursorValue?.toString().trim();

    return OperationalMessagePage(
      messages: List<OperationalMessage>.unmodifiable(messages),
      nextCursor: cursor == null || cursor.isEmpty ? null : cursor,
    );
  }
}

String? _readRequiredText(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, dynamic item) => MapEntry(key.toString(), item));
  }
  return null;
}

List<Object?>? _asList(Object? value) {
  if (value is List<Object?>) return value;
  if (value is List) return value.cast<Object?>();
  return null;
}
