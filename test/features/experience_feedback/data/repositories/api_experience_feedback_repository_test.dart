import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/experience_feedback/data/repositories/api_experience_feedback_repository.dart';
import 'package:y4pido_app/features/experience_feedback/domain/entities/experience_feedback.dart';
import 'package:y4pido_app/features/experience_feedback/domain/repositories/experience_feedback_repository.dart';

void main() {
  test(
    'posts the general app feedback payload without operational IDs',
    () async {
      final dio = Dio();
      dio.options.headers['Authorization'] = 'Bearer customer-access-token';
      late RequestOptions capturedRequest;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedRequest = options;
            handler.resolve(
              Response<Object?>(requestOptions: options, statusCode: 201),
            );
          },
        ),
      );
      final repository = ApiExperienceFeedbackRepository(
        dio: dio,
        baseUrl: 'https://feedback.test/api/v1',
      );

      await repository.submit(
        ExperienceFeedback(
          userId: '42',
          userType: ExperienceFeedbackUserType.customer,
          rating: 5,
          comment: '  Muy fácil de usar.  ',
          createdAt: DateTime.utc(2026, 9, 3, 14, 30),
          idempotencyKey: 'customer-feedback-1',
        ),
      );

      expect(capturedRequest.path, 'https://feedback.test/api/v1/feedback');
      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.headers['Authorization'],
        'Bearer customer-access-token',
      );
      expect(capturedRequest.headers['Idempotency-Key'], 'customer-feedback-1');
      expect(capturedRequest.data, <String, Object?>{
        'userId': 42,
        'userType': 'CUSTOMER',
        'rating': 5,
        'comment': 'Muy fácil de usar.',
        'createdAt': '2026-09-03T14:30:00.000Z',
      });
      final payload = capturedRequest.data as Map<String, Object?>;
      expect(payload.containsKey('orderId'), isFalse);
      expect(payload.containsKey('merchantId'), isFalse);
      expect(payload.containsKey('driverId'), isFalse);
    },
  );

  test('omits an empty optional comment for a driver', () async {
    final dio = Dio();
    late Map<String, Object?> payload;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          payload = (options.data as Map).cast<String, Object?>();
          handler.resolve(
            Response<Object?>(requestOptions: options, statusCode: 204),
          );
        },
      ),
    );
    final repository = ApiExperienceFeedbackRepository(
      dio: dio,
      baseUrl: 'https://feedback.test/api/v1',
    );

    await repository.submit(
      ExperienceFeedback(
        userId: 'driver-8',
        userType: ExperienceFeedbackUserType.driver,
        rating: 1,
        comment: '   ',
        createdAt: DateTime.utc(2026, 9, 3),
        idempotencyKey: 'driver-feedback-1',
      ),
    );

    expect(payload['userType'], 'DRIVER');
    expect(payload['rating'], 1);
    expect(payload.containsKey('comment'), isFalse);
  });

  test('maps backend failures to non-technical retry copy', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException.badResponse(
              statusCode: 500,
              requestOptions: options,
              response: Response<Object?>(
                requestOptions: options,
                statusCode: 500,
                data: const <String, Object?>{
                  'detail': 'FEEDBACK_INSERT_FAILED',
                },
              ),
            ),
          );
        },
      ),
    );
    final repository = ApiExperienceFeedbackRepository(
      dio: dio,
      baseUrl: 'https://feedback.test/api/v1',
    );

    expect(
      () => repository.submit(
        ExperienceFeedback(
          userType: ExperienceFeedbackUserType.customer,
          rating: 3,
          createdAt: DateTime.utc(2026, 9, 3),
          idempotencyKey: 'customer-feedback-error',
        ),
      ),
      throwsA(
        isA<ExperienceFeedbackException>().having(
          (error) => error.message,
          'message',
          'No pudimos enviar tu valoración. Intenta nuevamente.',
        ),
      ),
    );
  });
}
