import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/core/map/pmtiles.dart';

/// Estratto reale del basemap Protomaps (zoom 13-15, centro di Torino).
Future<PmTilesArchive> fixtureArchive() async =>
    PmTilesArchive.open(MemoryRangeSource(await File('test/fixtures/torino-centro.pmtiles').readAsBytes()));

(int, int) tileOf(double lat, double lon, int z) {
  final n = 1 << z;
  final x = ((lon + 180) / 360 * n).floor();
  final r = lat * math.pi / 180;
  final y = ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor();
  return (x, y);
}

void main() {
  test('numerazione di Hilbert come nella specifica', () {
    expect(zxyToTileId(0, 0, 0), 0);
    expect(zxyToTileId(1, 0, 0), 1);
    expect(zxyToTileId(1, 0, 1), 2);
    expect(zxyToTileId(1, 1, 1), 3);
    expect(zxyToTileId(1, 1, 0), 4);
    expect(zxyToTileId(2, 0, 0), 5);
    expect(zxyToTileId(12, 3423, 1763), 19078479);
  });

  test('legge intestazione e tile dell\'estratto', () async {
    final archive = await fixtureArchive();
    expect(archive.header.minZoom, 13);
    expect(archive.header.maxZoom, 15);
    final (x, y) = tileOf(45.0705, 7.6857, 15); // piazza Castello
    final tile = await archive.tile(15, x, y);
    expect(tile, isNotNull);
    // Protobuf MVT: il primo campo è un layer (campo 3, tipo 2).
    expect(tile![0], 0x1a);
    expect(await archive.tile(15, x + 40, y), isNull);
    expect(await archive.tile(10, 0, 0), isNull);
  });
}
