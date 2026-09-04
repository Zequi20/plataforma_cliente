import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/network/problem_details.dart';

void main() {
  group('ProblemDetails parser', () {
    test('parses RFC 9457 core members and violations', () {
      final details = tryParseProblemDetails({
        'type': 'https://example.com/problems/validation',
        'title': 'Validation failed',
        'status': 400,
        'detail': 'There are validation errors.',
        'instance': '/orders',
        'violations': [
          {
            'path': 'items[0].quantity',
            'message': 'Quantity must be greater than zero',
            'code': 'MIN_VALUE',
          },
        ],
      });

      expect(details, isNotNull);
      expect(details?.type, equals('https://example.com/problems/validation'));
      expect(details?.status, equals(400));
      expect(details?.message(), equals('There are validation errors.'));
      expect(
        details?.message(preferViolation: true),
        equals('Quantity must be greater than zero'),
      );
      expect(details?.firstViolationMessage, isNotNull);
      expect(safeProblemMessage(details, preferViolation: true), isNull);
    });

    test('allows natural Spanish details intended for the interface', () {
      final details = tryParseProblemDetails({
        'status': 400,
        'detail': 'Revisa la dirección antes de continuar.',
      });

      expect(
        safeProblemMessage(details),
        'Revisa la dirección antes de continuar.',
      );
    });

    test('returns null for payloads that are not problem details', () {
      final details = tryParseProblemDetails({
        'data': {'id': 123},
        'ok': true,
      });

      expect(details, isNull);
    });

    test('resolves status from HTTP status or problem body', () {
      final request = RequestOptions(path: '/orders');
      final errorWithHttpStatus = DioException(
        requestOptions: request,
        response: Response<Object?>(
          requestOptions: request,
          statusCode: 409,
          data: {
            'type': 'https://example.com/problems/conflict',
            'status': 409,
            'detail': 'Conflict',
          },
        ),
      );

      final errorWithProblemStatusOnly = DioException(
        requestOptions: request,
        response: Response<Object?>(
          requestOptions: request,
          data: {
            'type': 'https://example.com/problems/rate-limit',
            'status': 429,
            'detail': 'Too many requests',
          },
        ),
      );

      expect(
        resolveErrorStatusCode(
          errorWithHttpStatus,
          details: errorWithHttpStatus.problemDetails,
        ),
        equals(409),
      );
      expect(
        resolveErrorStatusCode(
          errorWithProblemStatusOnly,
          details: errorWithProblemStatusOnly.problemDetails,
        ),
        equals(429),
      );
    });
  });
}
