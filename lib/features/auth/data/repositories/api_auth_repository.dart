import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/problem_details.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({required Dio dio, this.baseUrl = AppEnv.authBaseUrl})
    : _dio = dio;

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
    debugPrint('BASE URL: $baseUrl');
    final loginUrl = '$baseUrl/auth/login';
    final payload = {'email': email.trim(), 'password': password};
    final response = await _postLogin(loginUrl: loginUrl, payload: payload);
    final data = _asMap(response.data);
    if (data == null) return null;

    final tokens = _asMap(data['tokens']);
    final accessToken =
        _readString(tokens, const ['accessToken', 'access_token', 'token']) ??
        _readString(data, const ['accessToken', 'access_token', 'token']);
    if (accessToken == null || accessToken.isEmpty) return null;

    final refreshToken =
        _readString(tokens, const ['refreshToken', 'refresh_token']) ??
        _readString(data, const ['refreshToken', 'refresh_token']);
    final userData = _asMap(data['user']);
    final userEmail =
        _readString(userData, const ['email']) ??
        _readString(data, const ['email']);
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
  }

  Future<Response<Object?>> _postLogin({
    required String loginUrl,
    required Map<String, Object?> payload,
  }) async {
    try {
      return await _dio.post<Object?>(
        loginUrl,
        data: payload,
        options: Options(
          headers: const {
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
    } on DioException catch (error) {
      debugPrint(
        'Login request failed -> '
        'uri: ${error.requestOptions.uri}, '
        'status: ${error.response?.statusCode}, '
        'message: ${error.message}, '
        'response: ${error.response?.data}',
      );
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
        options: Options(
          headers: const {
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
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

  String? _readString(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return null;
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      final value = raw.toString().trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }
}
