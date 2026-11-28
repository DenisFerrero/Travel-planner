import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import 'auth_models.dart';

/// Chiamate agli endpoint di autenticazione (senza l'interceptor di refresh).
class AuthRepository {
  AuthRepository([Dio? dio]) : _dio = dio ?? createDio();

  final Dio _dio;

  Future<void> requestOtp(String email) => callApi(() => _dio.post('/api/auth/otp/request', data: {'email': email}));

  Future<AuthSession> verifyOtp(String email, String code) async {
    final response = await callApi(() => _dio.post('/api/auth/otp/verify', data: {
          'email': email,
          'code': code,
          'device': _deviceName,
          'useCookie': kIsWeb,
        }));
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AuthSession> refresh(String? refreshToken) async {
    final response = await callApi(() => _dio.post('/api/auth/refresh', data: {
          'refreshToken': ?refreshToken,
          'device': _deviceName,
        }));
    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> logout(String? refreshToken) =>
      callApi(() => _dio.post('/api/auth/logout', data: {'refreshToken': ?refreshToken}));

  static String get _deviceName => kIsWeb ? 'web' : defaultTargetPlatform.name;
}
