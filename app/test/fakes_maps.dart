import 'dart:typed_data';

import 'package:travel_planner/core/map/offline_maps.dart';

/// Mappe scaricate tenute in memoria (test).
class MemoryOfflineMapStore implements OfflineMapStore {
  final areas = <String, OfflineArea>{};
  final tiles = <String, Map<int, Uint8List>>{};

  @override
  bool get supported => true;

  @override
  Future<OfflineArea?> area(String tripId) async => areas[tripId];

  @override
  Future<StoredTile?> tile(int tileId) async {
    for (final MapEntry(key: trip, value: byId) in tiles.entries) {
      if (byId[tileId] case final bytes?) return (bytes: bytes, compression: areas[trip]!.tileCompression);
    }
    return null;
  }

  @override
  Future<OfflineAreaWriter> begin(String tripId) async => _MemoryWriter(this, tripId);

  @override
  Future<void> delete(String tripId) async {
    areas.remove(tripId);
    tiles.remove(tripId);
  }

  @override
  Future<void> deleteAll() async {
    areas.clear();
    tiles.clear();
  }
}

class _MemoryWriter implements OfflineAreaWriter {
  _MemoryWriter(this.store, this.tripId);

  final MemoryOfflineMapStore store;
  final String tripId;
  final pending = <int, Uint8List>{};

  @override
  Future<void> add(Iterable<int> tileIds, Uint8List bytes) async {
    for (final id in tileIds) {
      pending[id] = bytes;
    }
  }

  @override
  Future<void> commit(OfflineArea area) async {
    store.areas[tripId] = area;
    store.tiles[tripId] = pending;
  }

  @override
  Future<void> abort() async {}
}
