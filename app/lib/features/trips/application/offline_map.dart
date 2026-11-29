import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/map/map_download.dart';
import '../../../core/map/offline_maps.dart';
import '../../../core/map/pmtiles.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Apre il basemap del server per scaricarne una zona (nullo se il server non ne pubblica uno).
final basemapArchiveOpenerProvider = Provider<Future<PmTilesArchive?> Function()>((ref) => () async {
      final config = await ref.read(basemapConfigProvider.future);
      return config == null ? null : PmTilesArchive.open(HttpRangeSource(config.url));
    });

/// Ora attuale (sostituibile nei test, per date stabili nei riferimenti grafici).
final offlineMapClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Vero se dal dispositivo si possono scaricare le mappe: app Android e basemap pubblicato dal server.
final offlineMapsAvailableProvider = Provider<bool>(
  (ref) => ref.watch(offlineMapStoreProvider).supported && ref.watch(basemapConfigProvider).value != null,
);

/// Luoghi del viaggio da vedere bene anche senza rete: tappe, partenze e arrivi delle giornate, alloggi.
List<LatLng> tripMapPoints(Trip trip) {
  final points = <String, LatLng>{};
  void add(double lat, double lon) => points['${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}'] = LatLng(lat, lon);
  for (final day in trip.days) {
    for (final s in day.stops) {
      add(s.latitude, s.longitude);
    }
    if (day.start case final a?) add(a.latitude, a.longitude);
    if (day.end case final a?) add(a.latitude, a.longitude);
  }
  for (final l in trip.lodgings) {
    add(l.latitude, l.longitude);
  }
  return points.values.toList();
}

class OfflineMapState {
  const OfflineMapState({this.loading = true, this.area, this.estimate, this.downloaded, this.total, this.error});

  final bool loading;
  final OfflineArea? area;

  /// Byte da scaricare per i luoghi attuali del viaggio; nullo finché non è calcolato (o senza rete).
  final int? estimate;

  /// Byte scaricati finora; nullo se non c'è uno scaricamento in corso.
  final int? downloaded;
  final int? total;
  final String? error;

  bool get downloading => downloaded != null;
}

final offlineMapProvider = NotifierProvider.family<OfflineMapController, OfflineMapState, String>(OfflineMapController.new);

/// Mappa offline di un viaggio. Lo scaricamento continua anche chiudendo la finestra.
class OfflineMapController extends Notifier<OfflineMapState> {
  OfflineMapController(this.tripId);

  final String tripId;
  var _cancelled = false;
  (String, DownloadPlan, PmTilesArchive)? _plan;

  OfflineMapStore get _store => ref.read(offlineMapStoreProvider);

  @override
  OfflineMapState build() {
    unawaited(_load());
    return const OfflineMapState();
  }

  Future<void> _load() async {
    final area = await _store.area(tripId);
    if (ref.mounted) state = OfflineMapState(loading: false, area: area, estimate: state.estimate);
  }

  /// Piano per i luoghi indicati, riusato se non sono cambiati.
  Future<(DownloadPlan, PmTilesArchive)?> _planFor(List<LatLng> points) async {
    final key = points.map((p) => '${p.latitude},${p.longitude}').join(';');
    if (_plan case (final k, final plan, final archive) when k == key) return (plan, archive);
    final archive = await ref.read(basemapArchiveOpenerProvider)();
    if (archive == null) return null;
    final plan = await DownloadPlan.of(archive, tilesAround(points));
    _plan = (key, plan, archive);
    return (plan, archive);
  }

  /// Calcola quanto pesa la mappa dei luoghi attuali (serve la rete).
  Future<void> estimate(List<LatLng> points) async {
    try {
      final result = await _planFor(points);
      if (result != null && ref.mounted) state = _copy(estimate: result.$1.bytes);
    } catch (_) {
      // Senza rete la dimensione resta sconosciuta.
    }
  }

  Future<void> download(List<LatLng> points) async {
    if (state.downloading || points.isEmpty) return;
    _cancelled = false;
    state = _copy(downloaded: 0, error: null);
    OfflineAreaWriter? writer;
    try {
      final result = await _planFor(points);
      if (result == null) throw StateError('Basemap non disponibile');
      final (plan, archive) = result;
      state = _copy(downloaded: 0, total: plan.bytes, estimate: plan.bytes);
      writer = await _store.begin(tripId);
      await downloadTiles(
        archive,
        plan,
        writer,
        onProgress: (bytes) => state = _copy(downloaded: bytes),
        isCancelled: () => _cancelled,
      );
      final area = OfflineArea(
        tripId: tripId,
        points: points,
        tiles: plan.tiles,
        bytes: plan.bytes,
        tileCompression: archive.header.tileCompression,
        downloadedAt: ref.read(offlineMapClockProvider)(),
      );
      await writer.commit(area);
      state = OfflineMapState(loading: false, area: area, estimate: plan.bytes);
    } on DownloadCancelled {
      await writer?.abort();
      state = OfflineMapState(loading: false, area: state.area, estimate: state.estimate);
    } catch (_) {
      await writer?.abort();
      // Il piano potrebbe riferirsi a un basemap aggiornato nel frattempo: si ricalcola al prossimo tentativo.
      _plan = null;
      state = OfflineMapState(
        loading: false,
        area: state.area,
        estimate: state.estimate,
        error: 'Scaricamento interrotto. Controlla la connessione e riprova.',
      );
    }
  }

  void cancel() => _cancelled = true;

  Future<void> delete() async {
    await _store.delete(tripId);
    state = OfflineMapState(loading: false, estimate: state.estimate);
  }

  OfflineMapState _copy({int? estimate, int? downloaded, int? total, Object? error = _keep}) => OfflineMapState(
        loading: state.loading,
        area: state.area,
        estimate: estimate ?? state.estimate,
        downloaded: downloaded ?? state.downloaded,
        total: total ?? state.total,
        error: identical(error, _keep) ? state.error : error as String?,
      );

  static const _keep = Object();
}
