import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as vtr;

import 'offline_maps.dart';
import 'pmtiles.dart';

/// Mappa indicata dal server: basemap vettoriale e/o tile raster (nulli se non configurati).
class MapConfig {
  const MapConfig({this.basemap, this.tiles});

  final BasemapConfig? basemap;
  final RasterTiles? tiles;

  factory MapConfig.fromJson(Map<String, dynamic> json, String base) => MapConfig(
        basemap: json['basemap'] == null ? null : BasemapConfig.fromJson(json['basemap'] as Map<String, dynamic>, base),
        tiles: json['tiles'] == null ? null : RasterTiles.fromJson(json['tiles'] as Map<String, dynamic>),
      );
}

/// Tile raster ({z}/{x}/{y}), usati dove non c'è il basemap.
class RasterTiles {
  const RasterTiles({required this.url, required this.attribution});

  final String url;
  final String attribution;

  factory RasterTiles.fromJson(Map<String, dynamic> json) =>
      RasterTiles(url: json['url'] as String, attribution: json['attribution'] as String? ?? '© OpenStreetMap');
}

/// Basemap vettoriale pubblicato dal server (un file PMTiles servito da Caddy).
class BasemapConfig {
  const BasemapConfig({required this.url, required this.attribution});

  /// Indirizzo assoluto del file .pmtiles.
  final String url;
  final String attribution;

  /// [base] = indirizzo dell'API, per gli indirizzi relativi (es. "/tiles/basemap.pmtiles").
  factory BasemapConfig.fromJson(Map<String, dynamic> json, String base) => BasemapConfig(
        url: Uri.parse('$base/').resolve(json['url'] as String).toString(),
        attribution: json['attribution'] as String? ?? '© OpenStreetMap',
      );
}

/// Sorgente "protomaps" del tema: ogni tile si cerca prima nelle mappe scaricate, poi sul server.
class BasemapTileProvider extends VectorTileProvider {
  BasemapTileProvider(this._source, this._offline);

  final RangeSource _source;
  final OfflineMapStore _offline;
  Future<PmTilesArchive>? _archive;

  /// Il basemap Protomaps arriva al livello 15; oltre si ingrandiscono i tile di quel livello.
  @override
  int get maximumZoom => 15;

  @override
  int get minimumZoom => 0;

  @override
  TileOffset get tileOffset => TileOffset.DEFAULT;

  Future<PmTilesArchive> archive() => _archive ??= PmTilesArchive.open(_source).catchError((Object e) {
        // Senza rete all'apertura si riproverà al tile successivo.
        _archive = null;
        throw e;
      });

  @override
  Future<Uint8List> provide(TileIdentity tile) async {
    final stored = await _offline.tile(zxyToTileId(tile.z, tile.x, tile.y));
    if (stored != null) return decompress(stored.bytes, stored.compression);
    final Uint8List? data;
    try {
      data = await (await archive()).tile(tile.z, tile.x, tile.y);
    } on DioException catch (e) {
      throw ProviderException(message: 'Tile $tile non scaricato: ${e.message}', retryable: Retryable.retry);
    }
    if (data == null) throw ProviderException(message: 'Tile $tile fuori dalla zona del basemap', statusCode: 404, retryable: Retryable.none);
    return data;
  }
}

/// Tema "light" di Protomaps (CC0), convertito in JSON da assets/map; con [dark] la sua versione scura, ricavata
/// con `tool/dark_map_theme.py`.
Future<vtr.Theme> loadBasemapTheme({bool dark = false}) async {
  final layers = jsonDecode(await rootBundle.loadString('assets/map/protomaps-${dark ? 'dark' : 'light'}.json')) as List;
  for (final layer in layers.cast<Map<String, dynamic>>()) {
    final layout = layer['layout'] as Map<String, dynamic>?;
    if (layer['type'] != 'symbol' || layout == null) continue;
    // Le etichette originali (script, "format", nomi in inglese) non sono supportate dal renderer: nome
    // italiano se c'è, altrimenti quello locale, con il carattere dell'app. Niente icone: il tema non ha le immagini.
    if (layout.containsKey('text-field')) {
      layout['text-font'] = ['Overpass'];
      layout['text-field'] = [
        'coalesce',
        ['get', 'name:it'],
        ['get', 'name'],
      ];
    }
    layout.remove('icon-image');
  }
  return vtr.ThemeReader().read({
    'version': 8,
    'sources': {
      'protomaps': {'type': 'vector'},
    },
    'layers': layers,
  });
}

class Basemap {
  const Basemap({required this.tiles, required this.theme, required this.darkTheme, required this.attribution});

  final BasemapTileProvider tiles;
  final vtr.Theme theme;

  /// Stessi tile con i colori di notte, per il tema scuro dell'app.
  final vtr.Theme darkTheme;
  final String attribution;
}
