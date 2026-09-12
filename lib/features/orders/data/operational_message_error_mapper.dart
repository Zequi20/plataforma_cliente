import 'package:dio/dio.dart';

import '../../../core/network/problem_details.dart';
import '../domain/repositories/orders_repository.dart';

OperationalMessageException operationalMessageExceptionFrom(Object error) {
  if (error is OperationalMessageException) return error;
  if (error is DioException) return operationalMessageExceptionFromDio(error);

  return const OperationalMessageException(
    'No pudimos procesar el mensaje. Intenta nuevamente.',
    failure: OperationalMessageFailure.unknown,
  );
}

OperationalMessageException operationalMessageExceptionFromDio(
  DioException error,
) {
  final problem = error.problemDetails;
  final statusCode = resolveErrorStatusCode(error, details: problem);
  final code = _problemCode(problem);
  final backendMessage = safeProblemMessage(
    problem,
    preferViolation: statusCode == 400 || statusCode == 422,
  );

  if (_isNetworkError(error, statusCode)) {
    return OperationalMessageException(
      'No pudimos conectarnos. Revisa tu conexión e intenta nuevamente.',
      failure: OperationalMessageFailure.network,
      statusCode: statusCode,
      code: code,
    );
  }

  if (statusCode == 400 || statusCode == 422) {
    return OperationalMessageException(
      backendMessage ?? 'Revisa el tipo y el texto del mensaje.',
      failure: OperationalMessageFailure.validation,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode == 401) {
    return OperationalMessageException(
      backendMessage ?? 'Tu sesión expiró. Vuelve a iniciar sesión.',
      failure: OperationalMessageFailure.unauthorized,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode == 403) {
    return OperationalMessageException(
      backendMessage ?? 'No tienes permiso para acceder a estos mensajes.',
      failure: OperationalMessageFailure.forbidden,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode == 404) {
    return OperationalMessageException(
      backendMessage ?? 'No se encontró el pedido solicitado.',
      failure: OperationalMessageFailure.notFound,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode == 409) {
    return OperationalMessageException(
      backendMessage ?? 'El pedido ya no permite enviar mensajes.',
      failure: OperationalMessageFailure.orderStateConflict,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode == 429) {
    return OperationalMessageException(
      backendMessage ??
          'Hay demasiados intentos. Espera un momento e intenta nuevamente.',
      failure: OperationalMessageFailure.rateLimited,
      statusCode: statusCode,
      code: code,
    );
  }
  if (statusCode != null && statusCode >= 500) {
    return OperationalMessageException(
      'El servicio de mensajes no está disponible por el momento.',
      failure: OperationalMessageFailure.server,
      statusCode: statusCode,
      code: code,
    );
  }

  return OperationalMessageException(
    backendMessage ?? 'No pudimos procesar el mensaje. Intenta nuevamente.',
    failure: OperationalMessageFailure.unknown,
    statusCode: statusCode,
    code: code,
  );
}

bool _isNetworkError(DioException error, int? statusCode) {
  if (statusCode != null) return false;
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
    case DioExceptionType.badCertificate:
      return true;
    case DioExceptionType.badResponse:
    case DioExceptionType.cancel:
    case DioExceptionType.unknown:
      return error.response == null;
  }
}

String? _problemCode(ProblemDetails? problem) {
  final extensionCode = problem?.extensions['code'];
  if (extensionCode != null && extensionCode.toString().trim().isNotEmpty) {
    return extensionCode.toString().trim();
  }

  for (final violation in problem?.violations ?? const <ProblemViolation>[]) {
    final code = violation.code?.trim();
    if (code != null && code.isNotEmpty) return code;
  }
  return null;
}
