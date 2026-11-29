import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:travel_planner/core/map/basemap.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/map/pmtiles.dart';
import 'package:travel_planner/features/trips/application/offline_map.dart';
import 'package:travel_planner/features/trips/presentation/map_background.dart';

import 'fakes_maps.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

const basemap = BasemapConfig(url: 'https://viaggi.example.com/tiles/basemap.pmtiles', attribution: '© OpenStreetMap');

/// Basemap di prova: estratto reale di Roma al livello 12 (i tile intorno alle tappe del viaggio di esempio).
Future<List<Override>> offlineMapOverrides(WidgetTester tester, MemoryOfflineMapStore store) async {
  final bytes = (await tester.runAsync(() => File('test/fixtures/roma-z12.pmtiles').readAsBytes()))!;
  return [
    offlineMapStoreProvider.overrideWithValue(store),
    basemapArchiveOpenerProvider.overrideWithValue(() => PmTilesArchive.open(MemoryRangeSource(bytes))),
    // La mappa della giornata resta senza sfondo: qui interessa solo lo scaricamento.
    basemapProvider.overrideWith((ref) async => null),
    offlineMapClockProvider.overrideWithValue(() => DateTime(2027, 4, 2, 21, 40)),
  ];
}

Future<void> openOfflineMap(WidgetTester tester) async {
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mappa offline'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('scarica, aggiorna ed elimina la mappa del viaggio', (tester) async {
    final store = MemoryOfflineMapStore();
    await pumpApp(
      tester,
      size: mobileSize,
      storage: FakeTokenStorage('refresh'),
      trips: FakeTripsRepository(withHotel: true, basemapConfig: basemap),
      overrides: await offlineMapOverrides(tester, store),
    );
    await openOfflineMap(tester);
    expect(find.textContaining('Occupa circa'), findsOneWidget);

    await tester.tap(find.text('Scarica'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Scaricata'), findsOneWidget);
    final area = store.areas['t-roma']!;
    expect(area.tiles, greaterThan(0));
    expect(store.tiles['t-roma'], isNotEmpty);

    // Un luogo nuovo lontano dai precedenti: la mappa va aggiornata.
    store.areas['t-roma'] = OfflineArea(
      tripId: 't-roma',
      points: const [LatLng(41.8902, 12.4922)],
      tiles: area.tiles,
      bytes: area.bytes,
      tileCompression: area.tileCompression,
      downloadedAt: area.downloadedAt,
    );
    await tester.tap(find.text('Chiudi'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.text('Roma in primavera').first));
    container.invalidate(offlineMapProvider('t-roma'));
    await tester.tap(find.byTooltip('Altre azioni'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mappa offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hai aggiunto luoghi'), findsOneWidget);

    await tester.tap(find.text('Elimina'));
    await tester.pumpAndSettle();
    expect(store.areas, isEmpty);
    expect(find.text('Scarica'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('senza basemap sul server niente mappe offline', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: [offlineMapStoreProvider.overrideWithValue(MemoryOfflineMapStore())]);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Altre azioni'));
    await tester.pumpAndSettle();
    expect(find.text('Mappa offline'), findsNothing);
    await unmountApp(tester);
  });
}
