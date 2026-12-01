import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import 'auth_models.dart';

/// Chiamate agli endpoint di autenticazione (senza l'interceptor di refresh).
class AuthRepository {
  AuthRepository([Dio? dio]) : _dio = dio ?? createDio();

  final Dio _dio;

  /// Pagina che avvia l'accesso con Authelia: l'API rimanda il browser alla pagina di accesso.
  Uri loginUrl({String? returnUrl}) => Uri.parse('$apiBaseUrl/api/auth/oidc/start').replace(queryParameters: {
        'target': kIsWeb ? 'web' : 'android',
        'returnUrl': ?returnUrl,
      });

  /// Scambia il codice monouso ricevuto al ritorno da Authelia con i token dell'app.
  Future<AuthSession> exchange(String code) async {
    final response = await callApi(() => _dio.post('/api/auth/oidc/exchange', data: {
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
