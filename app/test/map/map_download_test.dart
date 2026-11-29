import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travel_planner/core/map/map_download.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/map/offline_maps_io.dart';
import 'package:travel_planner/core/map/pmtiles.dart';

import 'pmtiles_test.dart' show fixtureArchive, tileOf;

/// Conta le richieste fatte all'archivio.
class _CountingSource implements RangeSource {
  _CountingSource(this.inner);

  final RangeSource inner;
  var requests = 0;

  @override
  Future<Uint8List> read(int offset, int length) {
    requests++;
    return inner.read(offset, length);
  }
}

void main() {
  const castello = LatLng(45.0705, 7.6857);

  test('dettaglio solo intorno ai luoghi, panoramica su tutta la zona', () {
    // Torino e Roma: la zona intera fino al livello 11, le vie solo intorno ai due luoghi.
    final ids = tilesAround([castello, const LatLng(41.8902, 12.4922)]);
    final (x, y) = tileOf(castello.latitude, castello.longitude, 15);
    expect(ids, contains(zxyToTileId(15, x, y)));
    final (mx, my) = tileOf(43.77, 11.25, 15); // Firenze, a metà strada
    expect(ids, isNot(contains(zxyToTileId(15, mx, my))));
    final (fx, fy) = tileOf(43.77, 11.25, 11);
    expect(ids, contains(zxyToTileId(11, fx, fy)));
    expect(ids.length, lessThan(3000));
  });

  test('piano con dimensione esatta e pezzi contigui scaricati insieme', () async {
    final archive = await fixtureArchive();
    final plan = await DownloadPlan.of(archive, tilesAround([castello], detailRadiusKm: 0.8));
    expect(plan.tiles, greaterThanOrEqualTo(3));
    expect(plan.bytes, plan.contents.fold<int>(0, (sum, c) => sum + c.length));
    expect(plan.bytes, greaterThan(10000));
  });

  test("pezzi vicini nell'archivio in una sola richiesta", () {
    final plan = DownloadPlan([
      PlannedContent(0, 1000),
      PlannedContent(1000, 500),
      PlannedContent(1600, 400), // piccolo buco: stessa richiesta
      PlannedContent(500000, 100), // lontano: richiesta a parte
      PlannedContent(500100, 1100000), // oltre la dimensione massima di una richiesta
    ]);
    expect([for (final c in plan.chunks()) c.length], [3, 1, 1]);
  });

  test('scarica i tile e li legge dal dispositivo senza rete', () async {
    final bytes = await File('test/fixtures/torino-centro.pmtiles').readAsBytes();
    final source = _CountingSource(MemoryRangeSource(bytes));
    final archive = await PmTilesArchive.open(source);
    final plan = await DownloadPlan.of(archive, tilesAround([castello], detailRadiusKm: 0.8));
    final root = await Directory.systemTemp.createTemp('offline-maps');
    addTearDown(() => root.delete(recursive: true));
    final store = FileOfflineMapStore(() async => root);

    source.requests = 0;
    final progress = <int>[];
    final writer = await store.begin('trip-1');
    await downloadTiles(archive, plan, writer, onProgress: progress.add);
    await writer.commit(OfflineArea(
      tripId: 'trip-1',
      points: const [castello],
      tiles: plan.tiles,
      bytes: plan.bytes,
      tileCompression: archive.header.tileCompression,
      downloadedAt: DateTime(2027, 4, 10),
    ));
    expect(source.requests, plan.chunks().length);
    expect(progress.last, plan.bytes);

    final area = await store.area('trip-1');
    expect(area!.bytes, plan.bytes);
    expect(area.covers([const LatLng(45.0710, 7.6860)]), isTrue);
    expect(area.covers([const LatLng(45.0620, 7.6780)]), isFalse);

    final (x, y) = tileOf(castello.latitude, castello.longitude, 15);
    final stored = await store.tile(zxyToTileId(15, x, y));
    expect(decompress(stored!.bytes, stored.compression), await archive.tile(15, x, y));

    await store.delete('trip-1');
    expect(await store.area('trip-1'), isNull);
    expect(await store.tile(zxyToTileId(15, x, y)), isNull);
  });

  test('uno scaricamento annullato non tocca la mappa già salvata', () async {
    final archive = await fixtureArchive();
    final plan = await DownloadPlan.of(archive, tilesAround([castello], detailRadiusKm: 0.8));
    final root = await Directory.systemTemp.createTemp('offline-maps');
    addTearDown(() => root.delete(recursive: true));
    final store = FileOfflineMapStore(() async => root);
    final first = await store.begin('trip-1');
    await downloadTiles(archive, plan, first);
    await first.commit(OfflineArea(tripId: 'trip-1', points: const [castello], tiles: plan.tiles, bytes: plan.bytes, tileCompression: 2, downloadedAt: DateTime(2027)));

    final second = await store.begin('trip-1');
    await expectLater(downloadTiles(archive, plan, second, isCancelled: () => true), throwsA(isA<DownloadCancelled>()));
    await second.abort();
    expect((await store.area('trip-1'))!.bytes, plan.bytes);
    expect(Directory('${root.path}/trip-1.part').existsSync(), isFalse);
  });
}
