import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_controller.dart';
import '../config.dart';
import '../l10n.dart';
import '../offline/offline_interceptor.dart';
import '../offline/offline_store.dart';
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
  // La ripetizione dopo il rinnovo passa da un client a parte: dentro quello con le richieste in fila, un errore
  // della ripetizione aspetterebbe la fine della richiesta che la sta aspettando, e l'app si fermerebbe.
  final retry = Dio(dio.options)..interceptors.add(OfflineInterceptor(ref));
  bool signedOut(RequestOptions options) => options.extra[sessionExtra] != ref.read(offlineStoreProvider).session;
  dio.interceptors.add(QueuedInterceptorsWrapper(
    onRequest: (options, handler) {
      if (signedOut(options)) {
        // Nata prima di un'uscita: non parte con la sessione di chi è entrato dopo.
        return handler.reject(DioException(requestOptions: options, type: DioExceptionType.cancel));
      }
      final token = ref.read(authControllerProvider.notifier).accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
      handler.next(options);
    },
    onError: (error, handler) async {
      final alreadyRetried = error.requestOptions.extra['retried'] == true;
      if (error.response?.statusCode != 401 || alreadyRetried || signedOut(error.requestOptions)) return handler.next(error);

      final auth = ref.read(authControllerProvider.notifier);
      // Una richiesta partita insieme può aver già rinnovato la sessione: basta ripetere con il token nuovo.
      final renewed = auth.accessToken != null && error.requestOptions.headers['Authorization'] != 'Bearer ${auth.accessToken}';
      if (!renewed && !await auth.refreshSession() || signedOut(error.requestOptions)) return handler.next(error);

      final options = error.requestOptions
        ..extra['retried'] = true
        ..headers['Authorization'] = 'Bearer ${auth.accessToken}';
      // Un modulo con un file si legge una volta sola: per ripetere l'invio ne serve una copia.
      if (options.data case final FormData form) options.data = form.clone();
      try {
        retry.httpClientAdapter = dio.httpClientAdapter;
        handler.resolve(await retry.fetch(options));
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
