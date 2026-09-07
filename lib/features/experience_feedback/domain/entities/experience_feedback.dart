import 'package:flutter/foundation.dart';

enum ExperienceFeedbackUserType {
  customer('CUSTOMER'),
  driver('DRIVER');

  const ExperienceFeedbackUserType(this.apiValue);

  final String apiValue;
}

@immutable
class ExperienceFeedback {
  const ExperienceFeedback({
    required this.userType,
    required this.rating,
    required this.createdAt,
    required this.idempotencyKey,
    this.userId,
    this.comment,
  });

  final String? userId;
  final ExperienceFeedbackUserType userType;
  final int rating;
  final String? comment;
  final DateTime createdAt;
  final String idempotencyKey;
}
