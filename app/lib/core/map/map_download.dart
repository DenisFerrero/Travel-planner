import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'offline_maps.dart';
import 'pmtiles.dart';

/// Tile da scaricare per consultare senza rete i luoghi di un viaggio: tutta la zona con poco dettaglio
/// (fino a [overviewZoom]) e, intorno a ogni luogo, le vie fino al massimo dettaglio del basemap.
///
/// Così un viaggio tra più città resta leggero: il dettaglio serve solo dove si va davvero.
Set<int> tilesAround(
  List<LatLng> points, {
  int overviewZoom = 11,
  int maxZoom = 15,
  double detailRadiusKm = 1.5,
  double marginKm = 5,
}) {
  if (points.isEmpty) return {};
  final ids = <int>{};
  final lats = points.map((p) => p.latitude), lons = points.map((p) => p.longitude);
  final bounds = _box(lats.reduce(math.min), lons.reduce(math.min), lats.reduce(math.max), lons.reduce(math.max), marginKm);
  for (var z = 0; z <= overviewZoom; z++) {
    _addTiles(ids, z, bounds);
  }
  for (final p in points) {
    final box = _box(p.latitude, p.longitude, p.latitude, p.longitude, detailRadiusKm);
    for (var z = overviewZoom + 1; z <= maxZoom; z++) {
      _addTiles(ids, z, box);
    }
  }
  return ids;
}

typedef _Box = ({double south, double west, double north, double east});

_Box _box(double south, double west, double north, double east, double km) {
  final dLat = km / 111.32;
  final dLon = km / (111.32 * math.cos(((south + north) / 2) * math.pi / 180).clamp(0.01, 1));
  return (
    south: math.max(-85.05, south - dLat),
    west: math.max(-180, west - dLon),
    north: math.min(85.05, north + dLat),
    east: math.min(179.9999, east + dLon),
  );
}

void _addTiles(Set<int> ids, int z, _Box box) {
  final (x0, y0) = _tile(box.north, box.west, z);
  final (x1, y1) = _tile(box.south, box.east, z);
  for (var x = x0; x <= x1; x++) {
    for (var y = y0; y <= y1; y++) {
      ids.add(zxyToTileId(z, x, y));
    }
  }
}

(int, int) _tile(double lat, double lon, int z) {
  final n = 1 << z;
  final r = lat * math.pi / 180;
  final x = ((lon + 180) / 360 * n).floor().clamp(0, n - 1);
  final y = ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor().clamp(0, n - 1);
  return (x, y);
}

/// Contenuto da scaricare: un pezzo dell'archivio usato da uno o più tile.
class PlannedContent {
  PlannedContent(this.offset, this.length);

  final int offset;
  final int length;
  final tileIds = <int>[];
}

/// Cosa scaricare, con la dimensione esatta (letta dalle directory dell'archivio prima di scaricare i tile).
class DownloadPlan {
  DownloadPlan(this.contents);

  /// In ordine di posizione nell'archivio.
  final List<PlannedContent> contents;

  int get bytes => contents.fold(0, (sum, c) => sum + c.length);
  int get tiles => contents.fold(0, (sum, c) => sum + c.tileIds.length);

  static Future<DownloadPlan> of(PmTilesArchive archive, Set<int> tileIds) async {
    final byOffset = <int, PlannedContent>{};
    for (final id in tileIds) {
      final entry = await archive.entry(id);
      // Fuori dalla zona dell'archivio: la mappa lì resta vuota.
      if (entry == null) continue;
      byOffset.putIfAbsent(entry.offset, () => PlannedContent(entry.offset, entry.length)).tileIds.add(id);
    }
    return DownloadPlan(byOffset.values.toList()..sort((a, b) => a.offset.compareTo(b.offset)));
  }

  /// Pezzi vicini nell'archivio scaricati con una sola richiesta: i tile di una zona sono quasi contigui.
  List<List<PlannedContent>> chunks({int maxGap = 64 * 1024, int maxBytes = 1024 * 1024}) {
    final chunks = <List<PlannedContent>>[];
    for (final c in contents) {
      final last = chunks.lastOrNull;
      if (last != null) {
        final start = last.first.offset, end = last.last.offset + last.last.length;
        if (c.offset - end <= maxGap && c.offset + c.length - start <= maxBytes) {
          last.add(c);
          continue;
        }
      }
      chunks.add([c]);
    }
    return chunks;
  }
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Scarica i tile del piano nella mappa in scrittura, con [parallel] richieste alla volta.
/// [onProgress] riceve i byte utili scaricati; [isCancelled] è controllato tra un pezzo e l'altro.
Future<void> downloadTiles(
  PmTilesArchive archive,
  DownloadPlan plan,
  OfflineAreaWriter writer, {
  void Function(int bytes)? onProgress,
  bool Function()? isCancelled,
  int parallel = 4,
}) async {
  final queue = plan.chunks().iterator;
  var done = 0;
  var failed = false;
  Future<void> worker() async {
    while (!failed) {
      if (isCancelled?.call() ?? false) throw const DownloadCancelled();
      if (!queue.moveNext()) return;
      final chunk = queue.current;
      final start = chunk.first.offset;
      final data = await archive.source.read(archive.header.tileDataOffset + start, chunk.last.offset + chunk.last.length - start);
      for (final c in chunk) {
        await writer.add(c.tileIds, Uint8List.fromList(Uint8List.sublistView(data, c.offset - start, c.offset - start + c.length)));
        done += c.length;
      }
      onProgress?.call(done);
    }
  }

  // Al primo errore gli altri finiscono il pezzo in corso e si fermano.
  Future<void> guarded() => worker().catchError((Object e) {
        failed = true;
        throw e;
      });

  await Future.wait([for (var i = 0; i < parallel; i++) guarded()]);
}
