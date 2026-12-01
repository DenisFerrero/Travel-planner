import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:travel_planner/core/map/basemap.dart';
import 'package:travel_planner/core/map/pmtiles.dart';

import '../helpers.dart';
import '../fakes_maps.dart';

class _CountingProvider extends BasemapTileProvider {
  _CountingProvider(super.source, super.offline);

  var served = 0;

  @override
  Future<Uint8List> provide(TileIdentity tile) async {
    final data = await super.provide(tile);
    served++;
    return data;
  }
}

void main() {
  setUpAll(loadAppFonts);

  // Il disegno dei tile è asincrono e il loro ordine varia: si verifica che il tema si legga e che i tile
  // dell'estratto si disegnino senza errori. Per vedere il risultato: matchesGoldenFile con --update-goldens.
  testWidgets('basemap vettoriale dall\'estratto di Torino', (tester) async {
    tester.view.physicalSize = const Size(600, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bytes = await tester.runAsync(() => File('test/fixtures/torino-centro.pmtiles').readAsBytes());
    final tiles = _CountingProvider(MemoryRangeSource(bytes!), MemoryOfflineMapStore());
    final theme = await tester.runAsync(loadBasemapTheme);
    final cache = (await tester.runAsync(() => Directory.systemTemp.createTemp('vector-cache')))!;
    addTearDown(() => cache.delete(recursive: true));
    await tester.pumpWidget(MaterialApp(
      home: FlutterMap(
        options: const MapOptions(initialCenter: LatLng(45.0705, 7.6845), initialZoom: 16.5),
        children: [
          VectorTileLayer(
            tileProviders: TileProviders({'protomaps': tiles}),
            theme: theme!,
            // L'analizzatore vede il Directory finto del pacchetto (per il web); in esecuzione è quello di dart:io.
            // ignore: return_of_invalid_type_from_closure
            cacheFolder: () async => cache,
          ),
        ],
      ),
    ));
    for (var i = 0; i < 20 && tiles.served < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tiles.served, greaterThanOrEqualTo(4));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  // Lo stile scuro (tool/dark_map_theme.py) cambia solo i colori: stessi livelli, nello stesso ordine.
  testWidgets('M34: stile scuro della basemap con gli stessi livelli del chiaro', (tester) async {
    final light = (await tester.runAsync(loadBasemapTheme))!;
    final dark = (await tester.runAsync(() => loadBasemapTheme(dark: true)))!;
    expect(dark.layers.map((l) => l.id), light.layers.map((l) => l.id));
    expect(dark.layers, isNotEmpty);
  });
}
