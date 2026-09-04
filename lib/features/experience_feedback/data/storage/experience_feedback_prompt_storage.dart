import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/entities/experience_feedback_prompt_state.dart';

abstract interface class ExperienceFeedbackPromptStorage {
  Future<ExperienceFeedbackPromptState> read(String scopeKey);

  Future<void> write(String scopeKey, ExperienceFeedbackPromptState state);
}

class SecureExperienceFeedbackPromptStorage
    implements ExperienceFeedbackPromptStorage {
  SecureExperienceFeedbackPromptStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyPrefix = 'experience_feedback_prompt_v1_';

  final FlutterSecureStorage _storage;

  @override
  Future<ExperienceFeedbackPromptState> read(String scopeKey) async {
    final raw = await _storage.read(key: '$_keyPrefix$scopeKey');
    if (raw == null || raw.trim().isEmpty) {
      return const ExperienceFeedbackPromptState();
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const ExperienceFeedbackPromptState();
      return _stateFromJson(
        decoded.map(
          (key, dynamic value) =>
              MapEntry<String, dynamic>(key.toString(), value),
        ),
      );
    } catch (_) {
      return const ExperienceFeedbackPromptState();
    }
  }

  @override
  Future<void> write(String scopeKey, ExperienceFeedbackPromptState state) {
    return _storage.write(
      key: '$_keyPrefix$scopeKey',
      value: jsonEncode(_stateToJson(state)),
    );
  }
}

Map<String, Object?> _stateToJson(ExperienceFeedbackPromptState state) {
  return <String, Object?>{
    'sessionCount': state.sessionCount,
    if (state.lastPromptedAt != null)
      'lastPromptedAt': state.lastPromptedAt!.toUtc().toIso8601String(),
    if (state.lastSubmittedAt != null)
      'lastSubmittedAt': state.lastSubmittedAt!.toUtc().toIso8601String(),
    if (state.lastDismissedAt != null)
      'lastDismissedAt': state.lastDismissedAt!.toUtc().toIso8601String(),
  };
}

ExperienceFeedbackPromptState _stateFromJson(Map<String, dynamic> json) {
  return ExperienceFeedbackPromptState(
    sessionCount: _readInt(json['sessionCount']) ?? 0,
    lastPromptedAt: _readDate(json['lastPromptedAt']),
    lastSubmittedAt: _readDate(json['lastSubmittedAt']),
    lastDismissedAt: _readDate(json['lastDismissedAt']),
  );
}

int? _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

DateTime? _readDate(Object? value) {
  final raw = value?.toString().trim();
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toUtc();
}
