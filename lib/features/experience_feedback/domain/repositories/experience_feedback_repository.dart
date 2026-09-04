import '../entities/experience_feedback.dart';

abstract interface class ExperienceFeedbackRepository {
  Future<void> submit(ExperienceFeedback feedback);
}

class ExperienceFeedbackException implements Exception {
  const ExperienceFeedbackException(this.message);

  final String message;
}
