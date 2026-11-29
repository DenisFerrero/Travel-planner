import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

import '../../../core/config.dart';
import '../../../core/map/basemap.dart';
import '../../../core/map/offline_maps.dart';
import '../../../core/map/pmtiles.dart';
import '../data/trips_repository.dart';

/// URL dei tile raster, usati se il server non pubblica un basemap; nullo = solo percorso su fondo neutro.
final mapTileUrlProvider = Provider<String?>((ref) => mapTileUrl.isEmpty ? null : mapTileUrl);

/// Basemap vettoriale del server, anche senza rete per le zone scaricate. Nullo se il server non ne ha uno.
final basemapProvider = FutureProvider<Basemap?>((ref) async {
  final BasemapConfig? config;
  try {
    config = await ref.watch(basemapConfigProvider.future);
  } on Exception {
    return null;
  }
  if (config == null) return null;
  return Basemap(
    tiles: BasemapTileProvider(HttpRangeSource(config.url), ref.watch(offlineMapStoreProvider)),
    theme: await loadBasemapTheme(),
    attribution: config.attribution,
  );
});

/// Crediti dello sfondo della mappa (nullo senza sfondo).
final mapAttributionProvider = Provider<String?>((ref) {
  final basemap = ref.watch(basemapProvider);
  if (basemap.isLoading) return null;
  if (basemap.value case final b?) return b.attribution;
  return ref.watch(mapTileUrlProvider) == null ? null : mapAttribution;
});

/// Sfondo delle mappe: basemap vettoriale se disponibile, altrimenti tile raster.
class MapBackground extends ConsumerWidget {
  const MapBackground({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final basemap = ref.watch(basemapProvider);
    // Niente tile raster in attesa del basemap: si vedrebbe uno sfondo e poi l'altro.
    if (basemap.isLoading) return const SizedBox.shrink();
    if (basemap.value case final b?) {
      return VectorTileLayer(tileProviders: TileProviders({'protomaps': b.tiles}), theme: b.theme);
    }
    final url = ref.watch(mapTileUrlProvider);
    if (url == null) return const SizedBox.shrink();
    return TileLayer(urlTemplate: url, userAgentPackageName: 'travel_planner', maxZoom: 19);
  }
}
