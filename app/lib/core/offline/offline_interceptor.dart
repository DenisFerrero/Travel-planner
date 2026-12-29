import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ids.dart';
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
final _cacheable = RegExp(r'^/api/(trips(/[^/]+(/weather|/photos|/history|/deleted-stops)?)?|places(/visits)?|collections|checklist-templates|map|regions)$');

/// Extra delle richieste che inviano la coda offline: non vanno rimesse in coda. Contiene l'id della voce inviata.
const outboxExtra = 'outbox';

/// Extra con la sessione ([OfflineStore.session]) in cui è nata la richiesta: se nel frattempo la persona è uscita, la
/// risposta non si salva e la modifica non va in coda né parte a nome di chi è entrato dopo.
const sessionExtra = 'session';

/// Intestazioni delle modifiche (vedi `EditContext` nel server): identificativo della richiesta, uguale quando la si
/// ripete; secondi passati da una modifica fatta senza rete; versione del viaggio che si aveva davanti eliminando.
const requestKeyHeader = 'X-Request-Key';
const editAgeHeader = 'X-Edit-Age';
const baseVersionHeader = 'X-Base-Version';

/// Modifiche inviate e rimaste senza risposta: possono essere arrivate. Ripetendole (la persona ripreme "Salva") si usa
/// lo stesso identificativo e il server non le applica due volte.
class UnansweredRequests {
  static const _validity = Duration(minutes: 10);

  final _keys = <String, (String key, DateTime at)>{};

  /// Stessa persona, chiamata e contenuto; gli identificativi generati a ogni tentativo non contano.
  static String _signature(RequestOptions o) =>
      '${o.extra[sessionExtra]} ${o.method} ${o.path} ${jsonEncode(_withoutIds(o.data), toEncodable: (v) => '$v')}';

  static Object? _withoutIds(Object? value) => switch (value) {
        final Map<dynamic, dynamic> map => {for (final e in map.entries) if (e.key != 'id') '${e.key}': _withoutIds(e.value)},
        final List<dynamic> list => [for (final item in list) _withoutIds(item)],
        _ => value,
      };

  String keyFor(RequestOptions options) {
    final now = DateTime.now();
    _keys.removeWhere((_, entry) => now.difference(entry.$2) > _validity);
    return _keys[_signature(options)]?.$1 ?? newId();
  }

  void unanswered(RequestOptions options) {
    if (options.headers[requestKeyHeader] case final String key) _keys[_signature(options)] = (key, DateTime.now());
  }

  void answered(RequestOptions options) {
    if (_keys.isNotEmpty) _keys.remove(_signature(options));
  }
}

final unansweredRequestsProvider = Provider((ref) => UnansweredRequests());

/// Extra delle risposte servite dai dati sul dispositivo.
const offlineExtra = 'offline';

/// Rende l'app utilizzabile senza rete:
/// - salva le letture riuscite e le ripropone quando il server non risponde;
/// - tiene aggiornato il viaggio salvato con le risposte delle modifiche;
/// - senza rete mette in coda le modifiche che non richiedono i percorsi.
///
/// Il viaggio salvato è sempre quello del server; la coda gli si riapplica sopra ogni volta che lo si mostra, anche
/// nelle risposte: finché una modifica non è partita, non sparisce dallo schermo.
class OfflineInterceptor extends Interceptor {
  OfflineInterceptor(this.ref);

  final Ref ref;
  Future<void> _editing = Future.value();

  static final _tripPath = RegExp(r'^/api/trips/([^/]+)$');

  OfflineStore get _store => ref.read(offlineStoreProvider);

  bool _current(RequestOptions options) => options.extra[sessionExtra] == _store.session;

  static String _key(RequestOptions o) {
    final query = o.queryParameters.entries.where((e) => e.value != null).toList()..sort((a, b) => a.key.compareTo(b.key));
    return query.isEmpty ? o.path : '${o.path}?${query.map((e) => '${e.key}=${e.value}').join('&')}';
  }

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // Già offline: non si aspetta il timeout di connessione, si usa subito il dispositivo.
    options.extra[sessionExtra] ??= _store.session;
    if (options.method != 'GET' && options.data is! FormData && options.extra[outboxExtra] == null) await _describeEdit(options);
    if (options.extra[outboxExtra] == null && (ref.read(connectivityProvider) == NetworkStatus.offline || await _behindQueue(options))) {
      final local = await _local(options);
      if (local != null) return handler.resolve(local);
    }
    handler.next(options);
  }

  Future<void> _describeEdit(RequestOptions options) async {
    options.headers[requestKeyHeader] ??= ref.read(unansweredRequestsProvider).keyFor(options);
    if (options.method != 'DELETE') return;
    final tripId = tripOfPath(options.path);
    if (tripId == null) return;
    if ((await _store.read(tripCacheKey(tripId)))?.data case {'version': final int version}) options.headers[baseVersionHeader] ??= '$version';
  }

  /// Una modifica a un viaggio che ha già qualcosa in coda si mette in fila: inviata subito, quella più vecchia
  /// arriverebbe dopo.
  Future<bool> _behindQueue(RequestOptions options) async {
    if (options.method == 'GET' || options.data is FormData) return false;
    final tripId = tripOfPath(options.path);
    return tripId != null && (await _store.pending()).any((c) => c.tripId == tripId);
  }

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    final options = response.requestOptions;
    if (options.extra[offlineExtra] != true) {
      if (options.method != 'GET') ref.read(unansweredRequestsProvider).answered(options);
      ref.read(connectivityProvider.notifier).reportOnline();
      try {
        if (_current(options)) await _remember(options, response);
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
      if (answered) {
        ref.read(unansweredRequestsProvider).answered(err.requestOptions);
        ref.read(connectivityProvider.notifier).reportOnline();
      }
      return handler.next(err);
    }
    ref.read(connectivityProvider.notifier).reportOffline();
    if (err.requestOptions.extra[outboxExtra] != null || !_current(err.requestOptions)) return handler.next(err);

    final local = await _local(err.requestOptions);
    if (local != null) return handler.resolve(local);
    if (err.requestOptions.method != 'GET') ref.read(unansweredRequestsProvider).unanswered(err.requestOptions);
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
      // Della cronologia resta la prima pagina.
      if (_cacheable.hasMatch(options.path) && options.queryParameters['before'] == null) await _store.write(_key(options), response.data);
      if (_tripPath.firstMatch(options.path)?.group(1) case final tripId?) response.data = await _withPending(tripId, response.data);
      return;
    }
    final tripId = tripOfPath('${options.path}/');
    if (tripId == null) return;
    if (options.method == 'DELETE' && options.path == tripCacheKey(tripId)) {
      await _store.remove(tripCacheKey(tripId));
    } else if (response.data case final Map<String, dynamic> data when data['days'] is List && data['id'] == tripId) {
      // Le modifiche restituiscono il viaggio completo: il salvato resta allineato senza un'altra lettura.
      await _store.write(tripCacheKey(tripId), data);
      response.data = await _withPending(tripId, data, except: options.extra[outboxExtra] as int?);
    }
  }

  /// Il viaggio del server con sopra le modifiche ancora in coda ([except]: quella appena inviata, già compresa).
  Future<Object?> _withPending(String tripId, Object? data, {int? except}) async {
    final pending = [for (final c in await _store.pending()) if (c.tripId == tripId && c.id != except) c];
    if (pending.isEmpty || data is! Map) return data;
    var trip = mutableJson(data);
    for (final change in pending) {
      trip = applyOffline(trip, change.method, change.path, change.body, at: change.createdAt)?.trip ?? trip;
    }
    return trip;
  }

  /// Risposta costruita con i dati sul dispositivo, se possibile.
  Future<Response<dynamic>?> _local(RequestOptions options) async {
    if (!_current(options)) return null;
    if (options.method == 'GET') {
      final cached = _cacheable.hasMatch(options.path) ? await _store.read(_key(options)) : null;
      if (cached == null) return null;
      final tripId = _tripPath.firstMatch(options.path)?.group(1);
      return _response(options, tripId == null ? cached.data : await _withPending(tripId, cached.data));
    }
    // Una modifica alla volta: la seconda parte dal viaggio con la prima già dentro.
    final previous = _editing;
    final done = Completer<void>();
    _editing = done.future;
    await previous;
    try {
      return await _enqueue(options);
    } finally {
      done.complete();
    }
  }

  Future<Response<dynamic>?> _enqueue(RequestOptions options) async {
    final tripId = tripOfPath(options.path);
    final cached = tripId == null ? null : await _store.read(tripCacheKey(tripId));
    if (cached == null) return null;
    final body = options.data is Map ? (options.data as Map).cast<String, dynamic>() : null;
    final edit = applyOffline(mutableJson(await _withPending(tripId!, cached.data)), options.method, options.path, body);
    if (edit == null || !_current(options)) return null;

    await _store.enqueue(
        tripId: tripId,
        method: options.method,
        path: options.path,
        body: body,
        label: edit.label,
        requestKey: options.headers[requestKeyHeader] as String?,
        baseVersion: int.tryParse('${options.headers[baseVersionHeader]}'));
    return _response(options, edit.trip);
  }

  static Response<dynamic> _response(RequestOptions options, Object? data) =>
      Response<dynamic>(requestOptions: options..extra[offlineExtra] = true, data: data, statusCode: 200, extra: {offlineExtra: true});
}
