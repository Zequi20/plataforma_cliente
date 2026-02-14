import 'package:dio/dio.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({required Dio dio, this.baseUrl = _defaultAuthBaseUrl})
    : _dio = dio;

  static const String _defaultAuthBaseUrl = String.fromEnvironment(
    'AUTH_BASE_URL',
    defaultValue: 'http://localhost:3001/api/v1',
  );

  final Dio _dio;
  final String baseUrl;

  String? _accessToken;
  String? _refreshToken;

  @override
  String? get accessToken => _accessToken;

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '$baseUrl/auth/login',
        data: {'email': email.trim(), 'password': password},
        options: Options(headers: const {'Content-Type': 'application/json'}),
      );

      final data = _asMap(response.data);
      if (data == null) return null;

      final tokens = _asMap(data['tokens']);
      final accessToken = tokens?['accessToken']?.toString();
      if (accessToken == null || accessToken.isEmpty) return null;

      final refreshToken = tokens?['refreshToken']?.toString();
      final userData = _asMap(data['user']);
      final userEmail = userData?['email']?.toString().trim();
      final resolvedEmail = (userEmail != null && userEmail.isNotEmpty)
          ? userEmail
          : email.trim();

      _accessToken = accessToken;
      _refreshToken = refreshToken;
      _dio.options.headers['Authorization'] = 'Bearer $accessToken';

      return AuthSession(
        user: AppUser(email: resolvedEmail),
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } on DioException catch (error) {
      final statusCode = error.response?.statusCode;
      if (statusCode == 400 || statusCode == 401) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<void> logout() async {
    final refreshToken = _refreshToken;
    _accessToken = null;
    _refreshToken = null;
    _dio.options.headers.remove('Authorization');

    if (refreshToken == null || refreshToken.isEmpty) {
      return;
    }

    try {
      await _dio.post<Object?>(
        '$baseUrl/auth/logout',
        data: {'refreshToken': refreshToken},
        options: Options(headers: const {'Content-Type': 'application/json'}),
      );
    } on DioException {
      // Local logout should still succeed even if server call fails.
    }
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, dynamic item) => MapEntry(key.toString(), item));
    }
    return null;
  }
}
