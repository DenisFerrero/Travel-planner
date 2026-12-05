import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config.dart';
import 'auth_models.dart';

/// Chiamate agli endpoint di autenticazione (senza l'interceptor di refresh).
class AuthRepository {
  AuthRepository([Dio? dio]) : _dio = dio ?? createDio();

  final Dio _dio;

  /// Pagina che avvia l'accesso con Authelia: l'API rimanda il browser alla pagina di accesso. [challenge] è quella
  /// del verificatore che l'app presenterà a [exchange] (`loginChallenge`).
  Uri loginUrl({String? returnUrl, required String challenge}) =>
      Uri.parse('$apiBaseUrl/api/auth/oidc/start').replace(queryParameters: {
        'target': kIsWeb ? 'web' : 'android',
        'returnUrl': ?returnUrl,
        'challenge': challenge,
      });

  /// Scambia il codice monouso ricevuto al ritorno da Authelia con i token dell'app, con il verificatore della
  /// challenge mandata all'avvio.
  Future<AuthSession> exchange(String code, String verifier) async {
    final response = await callApi(() => _dio.post('/api/auth/oidc/exchange', data: {
          'code': code,
          'verifier': verifier,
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
