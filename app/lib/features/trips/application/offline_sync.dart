import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_interceptor.dart';
import '../../../core/offline/offline_store.dart';
import '../data/trips_repository.dart';
import 'trip_controller.dart';

/// Esito di un invio della coda: quante modifiche sono arrivate e quali il server ha rifiutato (con il motivo).
class SyncReport {
  const SyncReport({required this.sent, required this.rejected});

  final int sent;
  final List<(String label, String reason)> rejected;
}

final offlineSyncProvider = NotifierProvider<OfflineSync, SyncReport?>(OfflineSync.new);

/// Invia al server, nell'ordine, le modifiche fatte offline. Il server controlla i conflitti con la versione
/// che l'utente aveva davanti (baseVersion): una modifica rifiutata si scarta e viene segnalata.
class OfflineSync extends Notifier<SyncReport?> {
  Future<void>? _running;

  @override
  SyncReport? build() {
    // Al ritorno della rete si invia la coda; all'avvio anche quella rimasta dalla volta precedente.
    ref.listen(connectivityProvider, (previous, next) {
      if (previous == NetworkStatus.offline && next == NetworkStatus.online) unawaited(flush());
    });
    Future.microtask(flush);
    return null;
  }

  Future<void> flush() => _running ??= _flush().whenComplete(() => _running = null);

  Future<void> _flush() async {
    final store = ref.read(offlineStoreProvider);
    final pending = await store.pending();
    if (pending.isEmpty) return;

    final dio = ref.read(apiClientProvider);
    final touched = <String>{};
    final rejected = <(String, String)>[];
    var sent = 0;
    for (final change in pending) {
      try {
        await dio.request<Object?>(change.path, data: change.body, options: Options(method: change.method, extra: {outboxExtra: true}));
        sent++;
      } on DioException catch (e) {
        // Ancora senza rete: si riprova al prossimo ritorno della connessione.
        if (e.response == null) break;
        rejected.add((change.label, ApiException.fromDio(e).message));
      }
      await store.dequeue(change.id);
      touched.add(change.tripId);
    }

    for (final tripId in touched) {
      if (ref.read(tripControllerProvider(tripId).exists)) unawaited(ref.read(tripControllerProvider(tripId).notifier).reload());
    }
    ref.invalidate(tripsProvider);
    if (sent > 0 || rejected.isNotEmpty) state = SyncReport(sent: sent, rejected: rejected);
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
