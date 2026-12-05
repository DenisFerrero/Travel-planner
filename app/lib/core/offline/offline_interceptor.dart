import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n.dart';
import 'connectivity.dart';
import 'offline_edits.dart';
import 'offline_store.dart';

/// Il server non è raggiungibile e la richiesta non si può soddisfare con i dati salvati.
class OfflineUnavailable implements Exception {
  const OfflineUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Chiave della cache per un viaggio completo.
String tripCacheKey(String tripId) => '/api/trips/$tripId';

/// Letture che si conservano per l'uso offline (elenco e dettaglio dei viaggi, luoghi, collezioni, liste modello).
final _cacheable = RegExp(r'^/api/(trips(/[^/]+(/weather|/photos)?)?|places(/visits)?|collections|checklist-templates|map|regions)$');

/// Extra delle richieste che inviano la coda offline: non vanno rimesse in coda.
const outboxExtra = 'outbox';

/// Extra delle risposte servite dai dati sul dispositivo.
const offlineExtra = 'offline';

/// Rende l'app utilizzabile senza rete:
/// - salva le letture riuscite e le ripropone quando il server non risponde;
/// - tiene aggiornato il viaggio salvato con le risposte delle modifiche;
/// - senza rete applica sul dispositivo le modifiche che non richiedono i percorsi e le mette in coda.
class OfflineInterceptor extends Interceptor {
  OfflineInterceptor(this.ref);

  final Ref ref;

  OfflineStore get _store => ref.read(offlineStoreProvider);

  static String _key(RequestOptions o) {
    final query = o.queryParameters.entries.where((e) => e.value != null).toList()..sort((a, b) => a.key.compareTo(b.key));
    return query.isEmpty ? o.path : '${o.path}?${query.map((e) => '${e.key}=${e.value}').join('&')}';
  }

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // Già offline: non si aspetta il timeout di connessione, si usa subito il dispositivo.
    if (ref.read(connectivityProvider) == NetworkStatus.offline && options.extra[outboxExtra] != true) {
      final local = await _local(options);
      if (local != null) return handler.resolve(local);
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    final options = response.requestOptions;
    if (options.extra[offlineExtra] != true) {
      ref.read(connectivityProvider.notifier).reportOnline();
      try {
        await _remember(options, response);
      } catch (_) {
        // Salvare per l'offline è un di più: la risposta arriva comunque.
      }
    }
    handler.next(response);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    // Con l'API ferma dietro al proxy (502/504) si usano i dati sul dispositivo, come senza rete.
    final answered = err.response != null && !isServerDown(err.response);
    if (answered || err.type == DioExceptionType.cancel || err.error is OfflineUnavailable) {
      if (answered) ref.read(connectivityProvider.notifier).reportOnline();
      return handler.next(err);
    }
    ref.read(connectivityProvider.notifier).reportOffline();
    if (err.requestOptions.extra[outboxExtra] == true) return handler.next(err);

    final local = await _local(err.requestOptions);
    if (local != null) return handler.resolve(local);
    handler.next(DioException(
      requestOptions: err.requestOptions,
      type: DioExceptionType.connectionError,
      error: OfflineUnavailable(err.requestOptions.method == 'GET'
          ? l10n.offlineNotSaved
          : l10n.offlineNeedsConnection),
    ));
  }

  Future<void> _remember(RequestOptions options, Response<dynamic> response) async {
    if (options.method == 'GET') {
      if (_cacheable.hasMatch(options.path)) await _store.write(_key(options), response.data);
      return;
    }
    final tripId = tripOfPath('${options.path}/');
    if (tripId == null) return;
    if (options.method == 'DELETE' && options.path == tripCacheKey(tripId)) {
      await _store.remove(tripCacheKey(tripId));
    } else if (response.data case final Map<String, dynamic> data when data['days'] is List && data['id'] == tripId) {
      // Le modifiche restituiscono il viaggio completo: il salvato resta allineato senza un'altra lettura.
      await _store.write(tripCacheKey(tripId), data);
    }
  }

  /// Risposta costruita con i dati sul dispositivo, se possibile.
  Future<Response<dynamic>?> _local(RequestOptions options) async {
    if (options.method == 'GET') {
      final cached = _cacheable.hasMatch(options.path) ? await _store.read(_key(options)) : null;
      return cached == null ? null : _response(options, cached.data);
    }

    final tripId = tripOfPath(options.path);
    final cached = tripId == null ? null : await _store.read(tripCacheKey(tripId));
    if (cached == null) return null;
    final body = options.data is Map ? (options.data as Map).cast<String, dynamic>() : null;
    final edit = applyOffline(mutableJson(cached.data), options.method, options.path, body);
    if (edit == null) return null;

    // L'ora di salvataggio resta quella dell'ultimo dato ricevuto dal server.
    await _store.write(tripCacheKey(tripId!), edit.trip, at: cached.savedAt);
    await _store.enqueue(tripId: tripId, method: options.method, path: options.path, body: body, label: edit.label);
    return _response(options, edit.trip);
  }

  static Response<dynamic> _response(RequestOptions options, Object? data) =>
      Response<dynamic>(requestOptions: options..extra[offlineExtra] = true, data: data, statusCode: 200, extra: {offlineExtra: true});
}
