import 'offline_maps.dart';

OfflineMapStore createOfflineMapStore() => const _UnsupportedStore();

/// Sul web la mappa si legge solo dalla rete.
class _UnsupportedStore implements OfflineMapStore {
  const _UnsupportedStore();

  @override
  bool get supported => false;

  @override
  Future<OfflineArea?> area(String tripId) async => null;

  @override
  Future<StoredTile?> tile(int tileId) async => null;

  @override
  Future<OfflineAreaWriter> begin(String tripId) => throw UnsupportedError('Mappe offline non disponibili sul web');

  @override
  Future<void> delete(String tripId) async {}

  @override
  Future<void> deleteAll() async {}
}
