import 'dart:math';

import 'package:dio/dio.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/problem_details.dart';
import '../../domain/entities/experience_feedback.dart';
import '../../domain/repositories/experience_feedback_repository.dart';

class ApiExperienceFeedbackRepository implements ExperienceFeedbackRepository {
  ApiExperienceFeedbackRepository({
    required Dio dio,
    this.baseUrl = AppEnv.feedbackBaseUrl,
  }) : _dio = dio;

  final Dio _dio;
  final String baseUrl;

  @override
  Future<void> submit(ExperienceFeedback feedback) async {
    if (feedback.rating < 1 || feedback.rating > 5) {
      throw const ExperienceFeedbackException(
        'Selecciona una puntuación de 1 a 5 estrellas.',
      );
    }

    final comment = feedback.comment?.trim();
    final userId = feedback.userId?.trim();
    final payload = <String, Object?>{
      if (userId != null && userId.isNotEmpty) 'userId': _intOrString(userId),
      'userType': feedback.userType.apiValue,
      'rating': feedback.rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      'createdAt': feedback.createdAt.toUtc().toIso8601String(),
    };

    try {
      await _dio.post<Object?>(
        '$baseUrl/feedback',
        data: payload,
        options: Options(
          headers: <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
            'Idempotency-Key': _idempotencyKey(),
          },
        ),
      );
    } on DioException {
      throw const ExperienceFeedbackException(
        'No pudimos enviar tu valoración. Intenta nuevamente.',
      );
    } catch (_) {
      throw const ExperienceFeedbackException(
        'No pudimos enviar tu valoración. Intenta nuevamente.',
      );
    }
  }

  Object _intOrString(String value) => int.tryParse(value) ?? value;

  String _idempotencyKey() {
    final random = Random.secure();
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final entropy = List<int>.generate(
      4,
      (_) => random.nextInt(1 << 32),
    ).map((value) => value.toRadixString(16).padLeft(8, '0')).join();
    return 'feedback-$timestamp-$entropy';
  }
}
