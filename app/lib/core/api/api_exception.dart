import 'package:dio/dio.dart';

import '../offline/offline_interceptor.dart';

/// Errore restituito dall'API (ProblemDetails) o di rete, con un messaggio già pronto per l'utente.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.fieldErrors = const {}});

  final String message;
  final int? statusCode;
  final Map<String, List<String>> fieldErrors;

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (error.error case final OfflineUnavailable offline) return ApiException(offline.message);
    if (response == null) {
      return ApiException('Impossibile contattare il server. Controlla la connessione e riprova.');
    }

    final data = response.data;
    var message = 'Si è verificato un errore (codice ${response.statusCode}). Riprova.';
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
    return ApiException(message, statusCode: response.statusCode, fieldErrors: fieldErrors);
  }

  @override
  String toString() => message;
}
