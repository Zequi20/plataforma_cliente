import 'entities/experience_feedback_prompt_state.dart';

class ExperienceFeedbackPromptPolicy {
  const ExperienceFeedbackPromptPolicy({
    this.minimumSessions = 3,
    this.dismissedCooldown = const Duration(days: 7),
    this.submittedCooldown = const Duration(days: 30),
  });

  final int minimumSessions;
  final Duration dismissedCooldown;
  final Duration submittedCooldown;

  bool shouldPrompt({
    required ExperienceFeedbackPromptState state,
    required DateTime now,
  }) {
    if (state.sessionCount < minimumSessions) return false;

    final currentTime = now.toUtc();
    final lastSubmittedAt = state.lastSubmittedAt;
    if (lastSubmittedAt != null &&
        currentTime.difference(lastSubmittedAt) < submittedCooldown) {
      return false;
    }

    final lastDeferral = _latest(state.lastPromptedAt, state.lastDismissedAt);
    if (lastDeferral != null &&
        currentTime.difference(lastDeferral) < dismissedCooldown) {
      return false;
    }

    return true;
  }

  DateTime? _latest(DateTime? first, DateTime? second) {
    if (first == null) return second;
    if (second == null) return first;
    return first.isAfter(second) ? first : second;
  }
}
