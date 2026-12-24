import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_interceptor.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/l10n.dart';
import '../../auth/application/auth_controller.dart';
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

/// File in attesa di invio (scontrini, documenti, foto) di tutti i viaggi.
final pendingUploadsProvider = StreamProvider<List<PendingUpload>>((ref) => ref.watch(offlineStoreProvider).watchUploads());

/// Perché l'ultimo tentativo di una voce della coda non è riuscito, per id.
class QueueProblems {
  const QueueProblems({this.changes = const {}, this.uploads = const {}});

  final Map<int, String> changes;
  final Map<int, String> uploads;
}

final queueProblemsProvider = NotifierProvider<QueueProblemsNotifier, QueueProblems>(QueueProblemsNotifier.new);

class QueueProblemsNotifier extends Notifier<QueueProblems> {
  @override
  QueueProblems build() => const QueueProblems();

  void set(QueueProblems problems) => state = problems;
}

/// Risposte dopo cui una modifica in coda si riprova invece di scartarla: sessione da rinnovare (401), tempo scaduto
/// (408), troppe richieste (429), errore del server (5xx). Solo i rifiuti veri (dati non validi, conflitto, elemento
/// eliminato, permessi) la tolgono dalla coda.
bool isTemporaryError(int? statusCode) =>
    statusCode == 401 || statusCode == 408 || statusCode == 429 || (statusCode != null && statusCode >= 500);

/// Invia al server, nell'ordine, le modifiche fatte offline. Il server controlla i conflitti con la versione
/// che l'utente aveva davanti (baseVersion): una modifica rifiutata si scarta e viene segnalata.
///
/// Se una modifica trova un errore passeggero aspettano anche quelle dopo dello stesso viaggio (possono dipendere da
/// lei), non quelle degli altri; la coda riprova da sola, sempre più di rado.
class OfflineSync extends Notifier<SyncReport?> {
  /// Attese tra un tentativo e l'altro quando il server risponde ma non riesce.
  static const retryDelays = [Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 30), Duration(minutes: 1), Duration(minutes: 2), Duration(minutes: 5)];

  Future<void>? _running;

  Timer? _retry;
  var _failures = 0;
  var _known = 0;

  OfflineStore get _store => ref.read(offlineStoreProvider);

  @override
  SyncReport? build() {
    // Al ritorno della rete si invia la coda; all'avvio anche quella rimasta dalla volta precedente.
    ref.listen(connectivityProvider, (previous, next) {
      if (previous == NetworkStatus.offline && next == NetworkStatus.online) unawaited(flush());
    });
    // Rientrando dopo una sessione scaduta parte quello che aspettava.
    ref.listen(authControllerProvider, (previous, next) {
      if (next is Authenticated && previous is! Authenticated) unawaited(flush());
    });
    // Modifica messa in fila dietro ad altre con la rete presente.
    ref.listen(pendingChangesProvider, (_, next) {
      final count = next.value?.length ?? 0;
      if (count > _known && _retry == null && ref.read(connectivityProvider) == NetworkStatus.online) unawaited(flush());
      _known = count;
    });
    ref.onDispose(() => _retry?.cancel());
    Future.microtask(flush);
    return null;
  }

  /// La coda riparte da sola dopo [wait] (quello che chiede il server con un 429, un minuto se non lo dice), anche con
  /// la rete sempre presente.
  void retryAfter(Duration? wait) => _schedule(wait ?? const Duration(minutes: 1));

  void _schedule(Duration wait) {
    if (!ref.mounted) return;
    _retry?.cancel();
    _retry = Timer(wait, () {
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
    _retry?.cancel();
    _retry = null;
    return _running = _flush().whenComplete(() {
      _running = null;
      if (_again) {
        _again = false;
        unawaited(flush());
      }
    });
  }

  /// Toglie dalla coda una modifica che non parte (scelta dell'utente): il viaggio torna come lo ha il server.
  Future<void> discard(PendingChange change) async {
    await _store.dequeue(change.id);
    await _reload({change.tripId});
    unawaited(flush());
  }

  Future<void> discardUpload(PendingUpload upload) async {
    await _store.dequeueUpload(upload);
    unawaited(flush());
  }

  Future<void> _flush() async {
    final store = _store;
    final session = store.session;
    final run = _Run();

    // Finché la persona è la stessa: uscendo a metà invio il resto non parte.
    bool current() => ref.mounted && store.session == session && !run.stopped;

    final dio = ref.read(apiClientProvider);
    for (final change in await store.pending()) {
      if (!current()) break;
      if (run.blocked.contains(change.tripId) || !await store.isPending(change.id)) continue;
      try {
        // Età e non ora, che sul telefono può essere sbagliata: tra due modifiche della stessa persona vale l'ultima fatta.
        final age = DateTime.now().difference(change.createdAt).inSeconds;
        await dio.request<Object?>(change.path,
            data: change.body,
            options: Options(method: change.method, extra: {
              outboxExtra: change.id,
              sessionExtra: session
            }, headers: {
              requestKeyHeader: ?change.requestKey,
              baseVersionHeader: ?change.baseVersion?.toString(),
              editAgeHeader: '${age < 0 ? 0 : age}',
            }));
        run.sent++;
      } on DioException catch (e) {
        if (!current()) break;
        final error = ApiException.fromDio(e);
        if (e.response == null || isServerDown(e.response)) {
          // Senza rete o con l'API ferma: riparte tutto al ritorno del server.
          run.stopped = true;
          break;
        }
        if (_later(error, run)) {
          run.changes[change.id] = error.unknownRoute ? l10n.offlineServerOutdated : error.message;
          run.blocked.add(change.tripId);
          continue;
        }
        run.rejected.add((change.label, error.message));
      }
      await store.dequeue(change.id);
      run.touched.add(change.tripId);
    }
    if (current()) await _upload(store, run, current);
    if (!ref.mounted || store.session != session) return;

    ref.read(queueProblemsProvider.notifier).set(QueueProblems(changes: run.changes, uploads: run.uploads));
    if (run.failed) {
      _schedule(run.wait ?? retryDelays[_failures.clamp(0, retryDelays.length - 1)]);
      _failures++;
    } else if (!run.stopped) {
      _failures = 0;
    }
    if (run.touched.isEmpty) return;
    unawaited(_reload(run.touched));
    ref.invalidate(tripsProvider);
    if (run.sent > 0 || run.rejected.isNotEmpty) state = SyncReport(sent: run.sent, rejected: run.rejected);
  }

  Future<void> _reload(Set<String> tripIds) async {
    for (final tripId in tripIds) {
      if (ref.mounted && ref.read(tripControllerProvider(tripId).exists)) await ref.read(tripControllerProvider(tripId).notifier).reload(force: true);
    }
  }

  /// Vero se l'errore è passeggero e la voce resta in coda. Con la sessione da rinnovare o troppe richieste è inutile
  /// provare le altre.
  static bool _later(ApiException error, _Run run) {
    if (!isTemporaryError(error.statusCode) && !error.unknownRoute) return false;
    run.failed = true;
    if (error.statusCode == 429) {
      run.wait = error.retryAfter ?? const Duration(minutes: 1);
      run.stopped = true;
    } else if (error.statusCode == 401) {
      run.stopped = true;
    }
    return true;
  }

  /// File in coda (foto degli scontrini e dell'album): partono dopo le modifiche, così la spesa a cui si collegano
  /// esiste già. Un file rifiutato dal server (es. la spesa è stata eliminata, la foto è troppo grande) si scarta e
  /// viene segnalato; con un errore passeggero (es. Immich ferma) resta in coda e si passa agli altri.
  Future<void> _upload(OfflineStore store, _Run run, bool Function() current) async {
    final repository = ref.read(tripsRepositoryProvider);
    for (final upload in await store.pendingUploads()) {
      if (!current()) return;
      final photo = upload.kind == PendingUpload.photo;
      // Un allegato può collegarsi a una spesa che è ancora in coda.
      if (!photo && run.blocked.contains(upload.tripId)) continue;
      final label = photo ? l10n.photoUploadLabel(upload.fileName) : l10n.receiptUploadLabel(upload.fileName);
      // Le foto (e i video, anche di centinaia di MB) partono dal file senza leggerlo tutto, dove c'è un file.
      final path = photo ? await store.uploadPath(upload) : null;
      final bytes = path == null ? await store.uploadBytes(upload) : null;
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
          if (!current()) return;
          if (e.statusCode == null) {
            run.stopped = true;
            return;
          }
          if (_later(e, run)) {
            run.uploads[upload.id] = e.unknownRoute ? l10n.offlineServerOutdated : e.message;
            continue;
          }
          run.rejected.add((label, e.message));
        }
      } else {
        run.rejected.add((label, l10n.offlineFileMissing));
      }
      await store.dequeueUpload(upload);
      run.touched.add(upload.tripId);
    }
  }
}

/// Un giro di invio della coda.
class _Run {
  final touched = <String>{};
  final rejected = <(String, String)>[];
  final changes = <int, String>{};
  final uploads = <int, String>{};

  /// Viaggi con una modifica che aspetta: quelle dopo non la scavalcano.
  final blocked = <String>{};
  var sent = 0;
  var failed = false;
  var stopped = false;
  Duration? wait;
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

/// Riparte da capo per ogni persona e a ogni rientro: uscendo i viaggi salvati si cancellano.
final _prefetchedProvider = Provider<Set<String>>((ref) {
  ref.watch(authControllerProvider.select((auth) => auth is Authenticated ? auth.user.id : null));
  return <String>{};
});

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
