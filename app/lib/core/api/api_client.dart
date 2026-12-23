import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controller.dart';
import '../config.dart';
import '../l10n.dart';
import '../offline/offline_interceptor.dart';
import 'api_exception.dart';
import 'http_adapter.dart';

Dio createDio() {
  final dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    contentType: Headers.jsonContentType,
  ));
  configureHttpAdapter(dio);
  // Messaggi del server (errori, email con il codice) nella lingua dell'app. L'indirizzo è quello del momento: al primo
  // avvio su Android si sceglie il server quando qualche client può esistere già.
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    options.baseUrl = apiBaseUrl;
    options.headers['Accept-Language'] = currentLanguage;
    handler.next(options);
  }));
  return dio;
}

/// Client per le chiamate autenticate: aggiunge il token e, su 401, rinnova la sessione una volta e riprova.
final apiClientProvider = Provider<Dio>((ref) {
  final dio = createDio();
  // Prima dell'autenticazione: da offline le risposte arrivano dai dati sul dispositivo senza chiedere token.
  dio.interceptors.add(OfflineInterceptor(ref));
  dio.interceptors.add(QueuedInterceptorsWrapper(
    onRequest: (options, handler) {
      final token = ref.read(authControllerProvider.notifier).accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
      handler.next(options);
    },
    onError: (error, handler) async {
      final alreadyRetried = error.requestOptions.extra['retried'] == true;
      if (error.response?.statusCode != 401 || alreadyRetried) return handler.next(error);

      final refreshed = await ref.read(authControllerProvider.notifier).refreshSession();
      if (!refreshed) return handler.next(error);

      final options = error.requestOptions
        ..extra['retried'] = true
        ..headers['Authorization'] = 'Bearer ${ref.read(authControllerProvider.notifier).accessToken}';
      try {
        handler.resolve(await dio.fetch(options));
      } on DioException catch (e) {
        handler.next(e);
      }
    },
  ));
  return dio;
});

/// Esegue una chiamata e converte gli errori Dio in [ApiException].
Future<Response<dynamic>> callApi(Future<Response<dynamic>> Function() request) async {
  try {
    return await request();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}
