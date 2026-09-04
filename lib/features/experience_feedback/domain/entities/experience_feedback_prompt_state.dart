import 'package:flutter/foundation.dart';

@immutable
class ExperienceFeedbackPromptState {
  const ExperienceFeedbackPromptState({
    this.sessionCount = 0,
    this.lastPromptedAt,
    this.lastSubmittedAt,
    this.lastDismissedAt,
  });

  final int sessionCount;
  final DateTime? lastPromptedAt;
  final DateTime? lastSubmittedAt;
  final DateTime? lastDismissedAt;

  ExperienceFeedbackPromptState copyWith({
    int? sessionCount,
    DateTime? lastPromptedAt,
    DateTime? lastSubmittedAt,
    DateTime? lastDismissedAt,
  }) {
    return ExperienceFeedbackPromptState(
      sessionCount: sessionCount ?? this.sessionCount,
      lastPromptedAt: lastPromptedAt ?? this.lastPromptedAt,
      lastSubmittedAt: lastSubmittedAt ?? this.lastSubmittedAt,
      lastDismissedAt: lastDismissedAt ?? this.lastDismissedAt,
    );
  }
}
