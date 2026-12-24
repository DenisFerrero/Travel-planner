import 'package:dio/dio.dart';

import '../l10n.dart';
import '../offline/offline_interceptor.dart';

/// Errore restituito dall'API (ProblemDetails) o di rete, con un messaggio già pronto per l'utente.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.fieldErrors = const {}, this.retryAfter, this.unknownRoute = false});

  final String message;
  final int? statusCode;
  final Map<String, List<String>> fieldErrors;

  /// Quando riprovare, dall'intestazione `Retry-After` (in secondi) di un 429.
  final Duration? retryAfter;

  /// Il server non conosce questa chiamata (è più vecchio dell'app): non è un elemento eliminato.
  final bool unknownRoute;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (error.error case final OfflineUnavailable offline) return ApiException(offline.message);
    if (response == null) {
      return ApiException(l10n.errorNoServer);
    }

    final data = response.data;
    var message = l10n.errorGeneric(response.statusCode ?? 0);
    final fieldErrors = <String, List<String>>{};
    if (data is Map) {
      if (data['errors'] is Map) {
        (data['errors'] as Map).forEach((key, value) {
          fieldErrors[key.toString().toLowerCase()] = [for (final v in value as List) v.toString()];
        });
        if (fieldErrors.isNotEmpty) message = fieldErrors.values.first.first;
      } else if (data['title'] is String) {
        message = data['title'] as String;
      }
    }
    final retryAfter = int.tryParse(response.headers.value('retry-after') ?? '');
    return ApiException(message, statusCode: response.statusCode, fieldErrors: fieldErrors,
        retryAfter: retryAfter == null ? null : Duration(seconds: retryAfter),
        unknownRoute: response.statusCode == 405 || response.statusCode == 404 && data is Map && data['code'] == 'unknown-route');
  }

  @override
  String toString() => message;
}
