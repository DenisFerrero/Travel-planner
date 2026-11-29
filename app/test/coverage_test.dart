import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/map/regions.dart';

import 'fakes_trips.dart';
import 'helpers.dart';
import 'trip_planning_test.dart' show openRomeTrip;

// Roma centro senza il Vaticano (Musei Vaticani a 12.4536 di longitudine).
const _centro = CoverageRegion(id: 'roma', name: 'Roma centro', west: 12.46, south: 41.85, east: 12.55, north: 41.95, routing: true, basemap: true);
const _tutta = CoverageRegion(id: 'lazio', name: 'Lazio', west: 11.4, south: 40.7, east: 14.1, north: 42.9, routing: true, basemap: true);

void main() {
  testWidgets('luoghi fuori dalle zone coperte: avviso con i nomi, che si può nascondere', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true, coverage: const [_centro]));

    final notice = find.byKey(const Key('coverage-notice'));
    expect(notice, findsOneWidget);
    expect(find.descendant(of: notice, matching: find.textContaining('fuori dalle zone coperte (Roma centro)')), findsOneWidget);
    expect(find.descendant(of: notice, matching: find.textContaining('tempi di percorso sono stimati e la mappa è meno dettagliata')), findsOneWidget);
    expect(find.descendant(of: notice, matching: find.textContaining('Musei Vaticani')), findsOneWidget);
    // L'hotel e le tappe in centro sono dentro la zona.
    expect(find.descendant(of: notice, matching: find.textContaining('Hotel Monti')), findsNothing);

    await tester.tap(find.byTooltip('Nascondi'));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
  });

  testWidgets('nessun avviso con il viaggio dentro le zone o senza zone dichiarate', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(coverage: const [_tutta]));
    expect(find.byKey(const Key('coverage-notice')), findsNothing);
  });

  testWidgets('nessun avviso se nelle zone non ci sono percorsi reali né mappa dettagliata', (tester) async {
    const spenta = CoverageRegion(id: 'roma', name: 'Roma centro', west: 12.46, south: 41.85, east: 12.55, north: 41.95);
    await openRomeTrip(tester, trips: FakeTripsRepository(coverage: const [spenta]));
    expect(find.byKey(const Key('coverage-notice')), findsNothing);
  });

  testWidgets('solo mappa dettagliata: l\'avviso parla della mappa, in inglese', (tester) async {
    const mappa = CoverageRegion(id: 'roma', name: 'Roma centro', west: 12.46, south: 41.85, east: 12.55, north: 41.95, basemap: true);
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(coverage: const [mappa]), locale: const Locale('en'));
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    expect(find.textContaining('outside the covered areas (Roma centro): the map there is less detailed'), findsOneWidget);
  });

  test('regione dal JSON del server', () {
    final region = CoverageRegion.fromJson({
      'id': 'torino', 'name': 'Torino', 'bbox': [7.55, 44.98, 7.78, 45.14], 'routing': true, 'transit': true, 'basemap': false,
    });
    expect(region.contains(45.07, 7.68), isTrue);
    expect(region.contains(45.07, 7.9), isFalse);
    expect((region.routing, region.transit, region.basemap), (true, true, false));
  });
}
