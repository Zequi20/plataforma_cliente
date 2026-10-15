import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/data/repositories/api_auth_repository.dart';
import 'package:y4pido_app/features/auth/data/storage/auth_session_storage.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/profile_update.dart';
import 'package:y4pido_app/features/auth/domain/repositories/auth_repository.dart';

void main() {
  const baseUrl = 'https://auth.test/api/v1';

  test('login detects and persists the customer role automatically', () async {
    final storage = _MemoryAuthSessionStorage();
    final dio = Dio();
    dio.httpClientAdapter = _CallbackAdapter((request) {
      expect(request.path, '$baseUrl/auth/login');
      return _jsonResponse(
        request,
        statusCode: 200,
        data: <String, Object?>{
          'user': <String, Object?>{
            'email': 'customer@example.com',
            'roles': <String>['CUSTOMER'],
          },
          'tokens': <String, Object?>{
            'accessToken': _jwt(<String, Object?>{
              'email': 'customer@example.com',
              'roles': <String>['CUSTOMER'],
              'customerId': 42,
            }),
            'refreshToken': 'refresh-token-customer',
          },
        },
      );
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: storage,
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    final session = await repository.login(
      email: 'customer@example.com',
      password: 'Password123!',
    );

    expect(session?.user.role, AppRole.customer);
    expect(session?.user.customerId, '42');
    expect(storage.value.role, AppRole.customer);
    expect(storage.value.refreshToken, 'refresh-token-customer');
    expect(
      dio.options.headers['Authorization'],
      'Bearer ${session?.accessToken}',
    );
  });

  test(
    'login rejects merchant accounts and revokes their issued tokens',
    () async {
      final storage = _MemoryAuthSessionStorage();
      final dio = Dio();
      var logoutRequests = 0;
      dio.httpClientAdapter = _CallbackAdapter((request) {
        if (request.path.endsWith('/auth/login')) {
          return _jsonResponse(
            request,
            statusCode: 200,
            data: <String, Object?>{
              'user': <String, Object?>{
                'email': 'merchant@example.com',
                'roles': <String>['MERCHANT'],
              },
              'tokens': <String, Object?>{
                'accessToken': _jwt(<String, Object?>{
                  'email': 'merchant@example.com',
                  'roles': <String>['MERCHANT'],
                }),
                'refreshToken': 'refresh-token-mismatch',
              },
            },
          );
        }
        if (request.path.endsWith('/auth/logout')) {
          logoutRequests += 1;
          return _jsonResponse(request, statusCode: 204);
        }
        throw StateError('Unexpected request: ${request.path}');
      });
      final repository = ApiAuthRepository(
        dio: dio,
        storage: storage,
        baseUrl: baseUrl,
      );
      addTearDown(repository.dispose);

      await expectLater(
        repository.login(
          email: 'merchant@example.com',
          password: 'Password123!',
        ),
        throwsA(
          isA<AuthRoleMismatchException>().having(
            (error) => error.message,
            'message',
            'Esta es la app para clientes. Tu cuenta es de comercio; '
                'usa la app de comercios para iniciar sesión.',
          ),
        ),
      );

      expect(logoutRequests, 1);
      expect(storage.value.hasTokens, isFalse);
      expect(repository.accessToken, isNull);
    },
  );

  test(
    'restore refreshes an expired access token and retries auth me',
    () async {
      final storage = _MemoryAuthSessionStorage(
        const StoredAuthSession(
          accessToken: 'expired-access-token',
          refreshToken: 'valid-refresh-token',
          role: AppRole.customer,
        ),
      );
      final nextAccessToken = _jwt(<String, Object?>{
        'email': 'customer@example.com',
        'roles': <String>['CUSTOMER'],
        'customerId': 73,
      });
      final dio = Dio();
      var meRequests = 0;
      var refreshRequests = 0;
      dio.httpClientAdapter = _CallbackAdapter((request) {
        if (request.path.endsWith('/auth/me')) {
          meRequests += 1;
          if (request.headers['Authorization'] ==
              'Bearer expired-access-token') {
            return _jsonResponse(
              request,
              statusCode: 401,
              data: const <String, Object?>{
                'title': 'Unauthorized',
                'status': 401,
              },
            );
          }
          expect(request.headers['Authorization'], 'Bearer $nextAccessToken');
          return _jsonResponse(
            request,
            statusCode: 200,
            data: const <String, Object?>{
              'email': 'customer@example.com',
              'roles': <String>['CUSTOMER'],
              'customerId': 73,
            },
          );
        }
        if (request.path.endsWith('/auth/refresh')) {
          refreshRequests += 1;
          return _jsonResponse(
            request,
            statusCode: 200,
            data: <String, Object?>{
              'accessToken': nextAccessToken,
              'refreshToken': 'rotated-refresh-token',
            },
          );
        }
        throw StateError('Unexpected request: ${request.path}');
      });
      final repository = ApiAuthRepository(
        dio: dio,
        storage: storage,
        baseUrl: baseUrl,
      );
      addTearDown(repository.dispose);

      final session = await repository.restoreSession();

      expect(session?.user.role, AppRole.customer);
      expect(session?.user.customerId, '73');
      expect(refreshRequests, 1);
      expect(meRequests, 2);
      expect(storage.value.accessToken, nextAccessToken);
      expect(storage.value.refreshToken, 'rotated-refresh-token');
    },
  );

  test(
    'restore clears a stored courier session and explains the app role',
    () async {
      final storage = _MemoryAuthSessionStorage(
        const StoredAuthSession(
          accessToken: 'courier-access-token',
          refreshToken: 'courier-refresh-token',
          role: AppRole.courier,
        ),
      );
      final dio = Dio();
      var logoutRequests = 0;
      dio.httpClientAdapter = _CallbackAdapter((request) {
        if (request.path.endsWith('/auth/me')) {
          return _jsonResponse(
            request,
            statusCode: 200,
            data: const <String, Object?>{
              'email': 'courier@example.com',
              'roles': <String>['COURIER'],
            },
          );
        }
        if (request.path.endsWith('/auth/logout')) {
          logoutRequests += 1;
          return _jsonResponse(request, statusCode: 204);
        }
        throw StateError('Unexpected request: ${request.path}');
      });
      final repository = ApiAuthRepository(
        dio: dio,
        storage: storage,
        baseUrl: baseUrl,
      );
      addTearDown(repository.dispose);

      await expectLater(
        repository.restoreSession(),
        throwsA(
          isA<AuthRoleMismatchException>().having(
            (error) => error.message,
            'message',
            'Esta es la app para clientes. Tu cuenta es de repartidor; '
                'usa la app de repartidores para iniciar sesión.',
          ),
        ),
      );

      expect(logoutRequests, 1);
      expect(storage.value.hasTokens, isFalse);
      expect(repository.accessToken, isNull);
    },
  );

  test(
    'restore clears an invalid refresh token and reports expired session',
    () async {
      final storage = _MemoryAuthSessionStorage(
        const StoredAuthSession(
          accessToken: 'invalid-access-token',
          refreshToken: 'invalid-refresh-token',
          role: AppRole.customer,
        ),
      );
      final dio = Dio();
      dio.httpClientAdapter = _CallbackAdapter((request) {
        return _jsonResponse(
          request,
          statusCode: 401,
          data: const <String, Object?>{
            'title': 'Invalid token',
            'status': 401,
          },
        );
      });
      final repository = ApiAuthRepository(
        dio: dio,
        storage: storage,
        baseUrl: baseUrl,
      );
      addTearDown(repository.dispose);

      await expectLater(
        repository.restoreSession(),
        throwsA(isA<AuthSessionExpiredException>()),
      );

      expect(storage.value.hasTokens, isFalse);
      expect(storage.clearCount, greaterThanOrEqualTo(1));
      expect(repository.accessToken, isNull);
      expect(dio.options.headers.containsKey('Authorization'), isFalse);
    },
  );

  test('parallel 401 responses share one refresh and retry once', () async {
    final storage = _MemoryAuthSessionStorage();
    final oldAccessToken = _jwt(<String, Object?>{
      'email': 'customer@example.com',
      'roles': <String>['CUSTOMER'],
      'generation': 1,
    });
    final nextAccessToken = _jwt(<String, Object?>{
      'email': 'customer@example.com',
      'roles': <String>['CUSTOMER'],
      'generation': 2,
    });
    final dio = Dio();
    var refreshRequests = 0;
    var retriedRequests = 0;
    dio.httpClientAdapter = _CallbackAdapter((request) async {
      if (request.path.endsWith('/auth/login')) {
        return _jsonResponse(
          request,
          statusCode: 200,
          data: <String, Object?>{
            'user': const <String, Object?>{
              'email': 'customer@example.com',
              'roles': <String>['CUSTOMER'],
            },
            'tokens': <String, Object?>{
              'accessToken': oldAccessToken,
              'refreshToken': 'refresh-token',
            },
          },
        );
      }
      if (request.path.endsWith('/auth/refresh')) {
        refreshRequests += 1;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _jsonResponse(
          request,
          statusCode: 200,
          data: <String, Object?>{
            'accessToken': nextAccessToken,
            'refreshToken': 'next-refresh-token',
          },
        );
      }
      if (request.path.contains('/orders/')) {
        if (request.headers['Authorization'] == 'Bearer $nextAccessToken') {
          retriedRequests += 1;
          return _jsonResponse(
            request,
            statusCode: 200,
            data: const <String, Object?>{'ok': true},
          );
        }
        return _jsonResponse(
          request,
          statusCode: 401,
          data: const <String, Object?>{'title': 'Unauthorized', 'status': 401},
        );
      }
      throw StateError('Unexpected request: ${request.path}');
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: storage,
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    await repository.login(
      email: 'customer@example.com',
      password: 'Password123!',
    );
    final responses = await Future.wait<Response<Object?>>([
      dio.get<Object?>('https://orders.test/api/v1/orders/1'),
      dio.get<Object?>('https://orders.test/api/v1/orders/2'),
    ]);

    expect(responses.every((response) => response.statusCode == 200), isTrue);
    expect(refreshRequests, 1);
    expect(retriedRequests, 2);
  });

  test('logout cannot be undone by a refresh already in flight', () async {
    final storage = _MemoryAuthSessionStorage();
    final oldAccessToken = _jwt(<String, Object?>{
      'email': 'customer@example.com',
      'roles': <String>['CUSTOMER'],
      'generation': 1,
    });
    final nextAccessToken = _jwt(<String, Object?>{
      'email': 'customer@example.com',
      'roles': <String>['CUSTOMER'],
      'generation': 2,
    });
    final refreshStarted = Completer<void>();
    final releaseRefresh = Completer<void>();
    final dio = Dio();
    var logoutRequests = 0;
    dio.httpClientAdapter = _CallbackAdapter((request) async {
      if (request.path.endsWith('/auth/login')) {
        return _jsonResponse(
          request,
          statusCode: 200,
          data: <String, Object?>{
            'user': const <String, Object?>{
              'email': 'customer@example.com',
              'roles': <String>['CUSTOMER'],
            },
            'tokens': <String, Object?>{
              'accessToken': oldAccessToken,
              'refreshToken': 'refresh-token',
            },
          },
        );
      }
      if (request.path.endsWith('/auth/refresh')) {
        refreshStarted.complete();
        await releaseRefresh.future;
        return _jsonResponse(
          request,
          statusCode: 200,
          data: <String, Object?>{
            'accessToken': nextAccessToken,
            'refreshToken': 'rotated-after-logout',
          },
        );
      }
      if (request.path.endsWith('/auth/logout')) {
        logoutRequests += 1;
        return _jsonResponse(request, statusCode: 204);
      }
      if (request.path.endsWith('/orders')) {
        return _jsonResponse(
          request,
          statusCode: 401,
          data: const <String, Object?>{'title': 'Unauthorized', 'status': 401},
        );
      }
      throw StateError('Unexpected request: ${request.path}');
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: storage,
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    await repository.login(
      email: 'customer@example.com',
      password: 'Password123!',
    );
    final requestExpectation = expectLater(
      dio.get<Object?>('https://orders.test/api/v1/orders'),
      throwsA(isA<DioException>()),
    );
    await refreshStarted.future;

    await repository.logout();
    releaseRefresh.complete();
    await requestExpectation;

    expect(repository.accessToken, isNull);
    expect(storage.value.hasTokens, isFalse);
    expect(logoutRequests, 2);
  });

  test('Google login opens a session and reports new accounts', () async {
    final storage = _MemoryAuthSessionStorage();
    final dio = Dio();
    Object? sentBody;
    dio.httpClientAdapter = _CallbackAdapter((request) {
      expect(request.path, '$baseUrl/auth/google');
      sentBody = request.data;
      return _jsonResponse(
        request,
        statusCode: 201,
        data: _customerAuthPayload(
          refreshToken: 'refresh-google',
          nickname: 'Ana Benítez',
          isNewUser: true,
        ),
      );
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: storage,
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    final session = await repository.loginWithGoogle(idToken: 'google-id');

    expect(sentBody, <String, Object?>{'idToken': 'google-id'});
    expect(session?.isNewUser, isTrue);
    expect(session?.user.nickname, 'Ana Benítez');
    expect(session?.user.phone, isNull);
    expect(storage.value.refreshToken, 'refresh-google');
  });

  test('Google login retries once after a concurrent sign-up', () async {
    final dio = Dio();
    var attempts = 0;
    dio.httpClientAdapter = _CallbackAdapter((request) {
      attempts += 1;
      if (attempts == 1) {
        return _jsonResponse(
          request,
          statusCode: 409,
          data: const <String, Object?>{
            'title': 'Account already exists',
            'status': 409,
          },
        );
      }
      return _jsonResponse(
        request,
        statusCode: 200,
        data: _customerAuthPayload(refreshToken: 'refresh-retry'),
      );
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: _MemoryAuthSessionStorage(),
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    final session = await repository.loginWithGoogle(idToken: 'google-id');

    expect(attempts, 2);
    expect(session?.isNewUser, isFalse);
    expect(session?.refreshToken, 'refresh-retry');
  });

  test('register only sends customer fields', () async {
    final dio = Dio();
    Object? sentBody;
    dio.httpClientAdapter = _CallbackAdapter((request) {
      expect(request.path, '$baseUrl/auth/register');
      sentBody = request.data;
      return _jsonResponse(
        request,
        statusCode: 201,
        data: _customerAuthPayload(refreshToken: 'refresh-register'),
      );
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: _MemoryAuthSessionStorage(),
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);

    await repository.register(
      email: ' ana@example.com ',
      password: 'Sup3rS3cret!',
      nickname: ' Ana ',
    );

    expect(sentBody, <String, Object?>{
      'email': 'ana@example.com',
      'password': 'Sup3rS3cret!',
      'nickname': 'Ana',
    });
  });

  test(
    'profile update sends only the included fields and emits the user',
    () async {
      final storage = _MemoryAuthSessionStorage();
      final dio = Dio();
      Object? patchBody;
      dio.httpClientAdapter = _CallbackAdapter((request) {
        if (request.path.endsWith('/auth/login')) {
          return _jsonResponse(
            request,
            statusCode: 200,
            data: _customerAuthPayload(refreshToken: 'refresh-profile'),
          );
        }
        if (request.method == 'PATCH' && request.path.endsWith('/auth/me')) {
          patchBody = request.data;
          return _jsonResponse(
            request,
            statusCode: 200,
            data: const <String, Object?>{
              'id': 31,
              'email': 'customer@example.com',
              'nickname': 'Ana',
              'phone': '0981123456',
              'roles': <String>['CUSTOMER'],
            },
          );
        }
        throw StateError('Unexpected request: ${request.path}');
      });
      final repository = ApiAuthRepository(
        dio: dio,
        storage: storage,
        baseUrl: baseUrl,
      );
      addTearDown(repository.dispose);
      await repository.login(email: 'customer@example.com', password: 'short');
      final emitted = repository.sessionChanges.first;

      final user = await repository.updateProfile(
        const ProfileUpdate.phone('0981123456'),
      );

      expect(patchBody, <String, Object?>{'phone': '0981123456'});
      expect(user.phone, '0981123456');
      expect(user.nickname, 'Ana');
      expect(user.customerId, '42');
      expect((await emitted)?.user.phone, '0981123456');
      expect(storage.value.refreshToken, 'refresh-profile');
    },
  );

  test('account deletion drops the local session without logout', () async {
    final storage = _MemoryAuthSessionStorage();
    final dio = Dio();
    var logoutRequests = 0;
    var deleteRequests = 0;
    dio.httpClientAdapter = _CallbackAdapter((request) {
      if (request.path.endsWith('/auth/login')) {
        return _jsonResponse(
          request,
          statusCode: 200,
          data: _customerAuthPayload(refreshToken: 'refresh-delete'),
        );
      }
      if (request.method == 'DELETE' && request.path.endsWith('/auth/me')) {
        deleteRequests += 1;
        return _jsonResponse(request, statusCode: 204);
      }
      if (request.path.endsWith('/auth/logout')) {
        logoutRequests += 1;
        return _jsonResponse(request, statusCode: 204);
      }
      throw StateError('Unexpected request: ${request.path}');
    });
    final repository = ApiAuthRepository(
      dio: dio,
      storage: storage,
      baseUrl: baseUrl,
    );
    addTearDown(repository.dispose);
    await repository.login(
      email: 'customer@example.com',
      password: 'Password123!',
    );

    await repository.deleteAccount();

    expect(deleteRequests, 1);
    expect(logoutRequests, 0);
    expect(repository.accessToken, isNull);
    expect(storage.value.hasTokens, isFalse);
    expect(dio.options.headers['Authorization'], isNull);
  });
}

Map<String, Object?> _customerAuthPayload({
  required String refreshToken,
  String? nickname,
  bool isNewUser = false,
}) {
  return <String, Object?>{
    'user': <String, Object?>{
      'id': 31,
      'email': 'customer@example.com',
      'nickname': nickname,
      'phone': null,
      'roles': <String>['CUSTOMER'],
    },
    'tokens': <String, Object?>{
      'accessToken': _jwt(<String, Object?>{
        'email': 'customer@example.com',
        'roles': <String>['CUSTOMER'],
        'customerId': 42,
      }),
      'refreshToken': refreshToken,
    },
    'isNewUser': isNewUser,
  };
}

class _MemoryAuthSessionStorage implements AuthSessionStorage {
  _MemoryAuthSessionStorage([
    this.value = const StoredAuthSession(
      accessToken: null,
      refreshToken: null,
      role: null,
    ),
  ]);

  StoredAuthSession value;
  int clearCount = 0;

  @override
  Future<void> clear() async {
    clearCount += 1;
    value = const StoredAuthSession(
      accessToken: null,
      refreshToken: null,
      role: null,
    );
  }

  @override
  Future<StoredAuthSession> read() async => value;

  @override
  Future<void> save({
    required String accessToken,
    required String? refreshToken,
    required AppRole role,
  }) async {
    value = StoredAuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      role: role,
    );
  }
}

typedef _RequestCallback =
    FutureOr<ResponseBody> Function(RequestOptions request);

class _CallbackAdapter implements HttpClientAdapter {
  _CallbackAdapter(this.callback);

  final _RequestCallback callback;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return callback(options);
  }
}

ResponseBody _jsonResponse(
  RequestOptions request, {
  required int statusCode,
  Object? data,
}) {
  return ResponseBody.fromString(
    data == null ? '' : jsonEncode(data),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

String _jwt(Map<String, Object?> claims) {
  final encoded = base64Url.encode(utf8.encode(jsonEncode(claims)));
  return 'header.${encoded.replaceAll('=', '')}.signature';
}
