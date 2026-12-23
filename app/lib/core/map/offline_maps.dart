import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'offline_maps_io.dart' if (dart.library.js_interop) 'offline_maps_web.dart';

/// Mappa scaricata per un viaggio: i tile della zona, consultabili senza rete.
class OfflineArea {
  const OfflineArea({
    required this.tripId,
    required this.points,
    required this.tiles,
    required this.bytes,
    required this.tileCompression,
    required this.downloadedAt,
  });

  final String tripId;

  /// Luoghi coperti con il massimo dettaglio (tappe, alloggi, partenze e arrivi al momento dello scaricamento).
  final List<LatLng> points;
  final int tiles;
  final int bytes;
  final int tileCompression;
  final DateTime downloadedAt;

  /// Vero se ogni punto è vicino a uno dei luoghi già scaricati (con il raggio di dettaglio la zona è coperta).
  bool covers(Iterable<LatLng> others) {
    const distance = Distance();
    return others.every((p) => points.any((q) => distance.as(LengthUnit.Meter, p, q) <= 300));
  }

  Map<String, dynamic> toJson() => {
        'tripId': tripId,
        'points': [for (final p in points) [p.latitude, p.longitude]],
        'tiles': tiles,
        'bytes': bytes,
        'tileCompression': tileCompression,
        'downloadedAt': downloadedAt.toIso8601String(),
      };

  factory OfflineArea.fromJson(Map<String, dynamic> json) => OfflineArea(
        tripId: json['tripId'] as String,
        points: [
          for (final p in json['points'] as List) LatLng((p as List)[0] as double, p[1] as double),
        ],
        tiles: json['tiles'] as int,
        bytes: json['bytes'] as int,
        tileCompression: json['tileCompression'] as int,
        downloadedAt: DateTime.parse(json['downloadedAt'] as String),
      );
}

/// Tile salvato: byte come nell'archivio (compressi secondo [compression]).
typedef StoredTile = ({Uint8List bytes, int compression});

/// Scrittura di una mappa in corso: si completa con [commit] o si scarta con [abort].
abstract interface class OfflineAreaWriter {
  /// Salva un contenuto condiviso da uno o più tile (es. mare aperto).
  Future<void> add(Iterable<int> tileIds, Uint8List bytes);

  Future<void> commit(OfflineArea area);

  Future<void> abort();
}

/// Mappe scaricate sul dispositivo. Solo Android: sul web lo spazio del browser non basta per i tile.
abstract interface class OfflineMapStore {
  bool get supported;

  Future<OfflineArea?> area(String tripId);

  /// Tile da una qualunque delle mappe scaricate.
  Future<StoredTile?> tile(int tileId);

  Future<OfflineAreaWriter> begin(String tripId);

  Future<void> delete(String tripId);

  /// Tutte le mappe scaricate, anche quelle lasciate a metà.
  Future<void> deleteAll();
}

/// Mappe scaricate di questo dispositivo.
OfflineMapStore deviceOfflineMapStore() => createOfflineMapStore();

final offlineMapStoreProvider = Provider<OfflineMapStore>((ref) => deviceOfflineMapStore());
