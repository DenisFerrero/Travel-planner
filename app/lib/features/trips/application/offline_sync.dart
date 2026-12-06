import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_interceptor.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/l10n.dart';
import '../data/budget_models.dart';
import '../data/trips_repository.dart';
import 'trip_controller.dart';

/// Esito di un invio della coda: quante modifiche sono arrivate e quali il server ha rifiutato (con il motivo).
class SyncReport {
  const SyncReport({required this.sent, required this.rejected});

  final int sent;
  final List<(String label, String reason)> rejected;
}

final offlineSyncProvider = NotifierProvider<OfflineSync, SyncReport?>(OfflineSync.new);

/// Risposte dopo cui una modifica in coda si riprova invece di scartarla: sessione da rinnovare (401), tempo scaduto
/// (408), troppe richieste (429), errore del server (5xx). Solo i rifiuti veri (dati non validi, conflitto, elemento
/// eliminato, permessi) la tolgono dalla coda.
bool isTemporaryError(int? statusCode) =>
    statusCode == 401 || statusCode == 408 || statusCode == 429 || (statusCode != null && statusCode >= 500);

/// Invia al server, nell'ordine, le modifiche fatte offline. Il server controlla i conflitti con la versione
/// che l'utente aveva davanti (baseVersion): una modifica rifiutata si scarta e viene segnalata.
class OfflineSync extends Notifier<SyncReport?> {
  Future<void>? _running;

  Timer? _retry;

  @override
  SyncReport? build() {
    // Al ritorno della rete si invia la coda; all'avvio anche quella rimasta dalla volta precedente.
    ref.listen(connectivityProvider, (previous, next) {
      if (previous == NetworkStatus.offline && next == NetworkStatus.online) unawaited(flush());
    });
    ref.onDispose(() => _retry?.cancel());
    Future.microtask(flush);
    return null;
  }

  /// Troppe richieste (429): la coda riparte da sola quando il server dice di riprovare (un minuto se non lo dice),
  /// anche con la rete sempre presente.
  void retryAfter(Duration? wait) {
    _retry?.cancel();
    _retry = Timer(wait ?? const Duration(minutes: 1), () {
      _retry = null;
      unawaited(flush());
    });
  }

  var _again = false;

  /// Invia la coda; se è già in corso, la ripete alla fine (es. una foto messa in coda nel frattempo).
  Future<void> flush() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _flush().whenComplete(() {
      _running = null;
      if (_again) {
        _again = false;
        unawaited(flush());
      }
    });
  }

  Future<void> _flush() async {
    final store = ref.read(offlineStoreProvider);
    final pending = await store.pending();

    final dio = ref.read(apiClientProvider);
    final touched = <String>{};
    final rejected = <(String, String)>[];
    var sent = 0;
    var retryLater = false;
    for (final change in pending) {
      try {
        await dio.request<Object?>(change.path, data: change.body, options: Options(method: change.method, extra: {outboxExtra: true}));
        sent++;
      } on DioException catch (e) {
        // Senza rete, API ferma o errore temporaneo: la modifica e quelle dopo restano in coda per il prossimo invio.
        if (e.response == null || isServerDown(e.response) || isTemporaryError(e.response!.statusCode)) {
          retryLater = true;
          break;
        }
        rejected.add((change.label, ApiException.fromDio(e).message));
      }
      await store.dequeue(change.id);
      touched.add(change.tripId);
    }
    if (!retryLater) await _upload(store, touched, rejected);

    for (final tripId in touched) {
      if (ref.read(tripControllerProvider(tripId).exists)) unawaited(ref.read(tripControllerProvider(tripId).notifier).reload());
    }
    if (touched.isEmpty) return;
    ref.invalidate(tripsProvider);
    if (sent > 0 || rejected.isNotEmpty) state = SyncReport(sent: sent, rejected: rejected);
  }

  /// File in coda (foto degli scontrini e dell'album): partono dopo le modifiche, così la spesa a cui si collegano
  /// esiste già. Un file rifiutato dal server (es. la spesa è stata eliminata, la foto è troppo grande) si scarta e
  /// viene segnalato; senza rete o con il server (o Immich) che non risponde resta in coda per la volta dopo.
  Future<void> _upload(OfflineStore store, Set<String> touched, List<(String, String)> rejected) async {
    final repository = ref.read(tripsRepositoryProvider);
    for (final upload in await store.pendingUploads()) {
      final photo = upload.kind == PendingUpload.photo;
      // Le foto (e i video, anche di centinaia di MB) partono dal file senza leggerlo tutto, dove c'è un file.
      final path = photo ? await store.uploadPath(upload.id) : null;
      final bytes = path == null ? await store.uploadBytes(upload.id) : null;
      if (path != null || bytes != null) {
        final links = upload.links;
        try {
          if (photo) {
            await repository.uploadPhoto(upload.tripId, bytes: bytes, path: path, fileName: upload.fileName, modifiedAt: upload.modifiedAt);
          } else {
            await repository.uploadAttachment(
              upload.tripId,
              bytes: bytes!,
              fileName: upload.fileName,
              links: AttachmentLinks(dayId: links['dayId'], stopId: links['stopId'], lodgingId: links['lodgingId'], expenseId: links['expenseId'], journeyLegId: links['journeyLegId']),
              id: upload.uploadId,
            );
          }
        } on ApiException catch (e) {
          if (e.statusCode == 429) retryAfter(e.retryAfter);
          if (e.statusCode == null || isTemporaryError(e.statusCode)) return;
          rejected.add((photo ? l10n.photoUploadLabel(upload.fileName) : l10n.receiptUploadLabel(upload.fileName), e.message));
        }
      }
      await store.dequeueUpload(upload.id);
      touched.add(upload.tripId);
    }
  }
}

/// Viaggi salvati sul dispositivo (consultabili anche offline).
final offlineTripIdsProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  ref.watch(tripsProvider);
  final keys = await ref.watch(offlineStoreProvider).keys('/api/trips/');
  return {for (final k in keys) if (!k.substring('/api/trips/'.length).contains('/')) k.substring('/api/trips/'.length)};
});

/// Quando è stato ricevuto dal server il viaggio salvato sul dispositivo.
final tripSavedAtProvider = FutureProvider.autoDispose.family<DateTime?, String>((ref, tripId) async {
  ref.watch(connectivityProvider);
  ref.watch(tripControllerProvider(tripId));
  return (await ref.watch(offlineStoreProvider).read(tripCacheKey(tripId)))?.savedAt;
});

final _prefetchedProvider = Provider<Set<String>>((ref) => <String>{});

/// Scarica in anticipo i viaggi in corso e futuri, così restano consultabili anche senza rete.
/// Ogni viaggio si scarica una volta per sessione; poi lo tengono aggiornato le modifiche e le aperture.
final offlinePrefetchProvider = FutureProvider.autoDispose<void>((ref) async {
  final trips = await ref.watch(tripsProvider.future);
  if (ref.read(connectivityProvider) == NetworkStatus.offline) return;
  final done = ref.read(_prefetchedProvider);
  final today = DateTime.now();
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  var fetched = false;
  for (final trip in trips) {
    if (trip.endDate.isBefore(yesterday) || !done.add(trip.id)) continue;
    try {
      await ref.read(tripsRepositoryProvider).get(trip.id);
      fetched = true;
    } on ApiException {
      done.remove(trip.id);
    }
  }
  if (fetched) ref.invalidate(offlineTripIdsProvider);
});
