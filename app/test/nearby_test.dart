import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/features/places/application/current_location.dart';
import 'package:travel_planner/features/places/data/nearby_models.dart';
import 'package:travel_planner/features/trips/application/navigation.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';

import 'fakes_trips.dart';
import 'helpers.dart';
import 'offline_ui_test.dart' show containerOf;
import 'today_test.dart' show FakeNavigationLauncher;

/// Le 9:30 del 10 aprile 2027 a Roma (UTC+2): il gruppo è al Colosseo, prima tappa della giornata d'esempio.
final _romeMorning = DateTime.utc(2027, 4, 10, 7, 30);

/// Posizione del telefono finta (a Torino, per distinguerla dai punti del viaggio).
Future<({double latitude, double longitude})> _inTurin() async => (latitude: 45.0703, longitude: 7.6869);

Future<FakeNavigationLauncher> _open(
  WidgetTester tester, {
  required FakePlacesRepository places,
  FakeTripsRepository? trips,
  Future<({double latitude, double longitude})> Function()? location,
  Size size = mobileSize,
}) async {
  final launcher = FakeNavigationLauncher();
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, places: places, overrides: [
    tripClockProvider.overrideWithValue(() => _romeMorning),
    navigationLauncherProvider.overrideWithValue(launcher),
    currentLocationProvider.overrideWithValue(location ?? _inTurin),
  ]);
  return launcher;
}

/// "Qui vicino" dalla scheda "Oggi" alle 9:30, al Colosseo (anche per i riferimenti grafici).
Future<void> openNearbyFromToday(WidgetTester tester, Size size, {Brightness brightness = Brightness.light}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true), brightness: brightness, overrides: [
    tripClockProvider.overrideWithValue(() => _romeMorning),
    currentLocationProvider.overrideWithValue(_inTurin),
  ]);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const Key('today-nearby')), 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('today-nearby')));
  await tester.pumpAndSettle();
}

Future<void> _tapResultAction(WidgetTester tester, int index, String action) async {
  await tester.tap(find.descendant(of: find.byKey(ValueKey('nearby-result-$index')), matching: find.byTooltip('Altre azioni')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('da "Oggi": intorno alla tappa attuale, apertura all\'ora del viaggio, solo aperti e aggiunta dopo la tappa', (tester) async {
    final places = FakePlacesRepository();
    final trips = FakeTripsRepository();
    final launcher = await _open(tester, places: places, trips: trips);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.byKey(const Key('today-nearby')), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('today-nearby')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Intorno a Colosseo'), findsOneWidget);
    expect(places.nearbyQueries.last, (lat: 41.8902, lon: 12.4922, category: NearbyCategory.restaurants, date: DateTime(2027, 4, 10), minute: 570));
    expect(find.text('Trattoria del Celio'), findsOneWidget);
    expect(find.text('140 m · 2 min a piedi'), findsOneWidget);
    expect(find.text('Aperto fino alle 15:00'), findsOneWidget);
    expect(find.text('Apre alle 18:30'), findsOneWidget);
    expect(find.text('Chiuso'), findsOneWidget);
    expect(find.text('Orari non noti'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nearby-only-open')));
    await tester.pumpAndSettle();
    expect(find.text('Trattoria del Celio'), findsOneWidget);
    expect(find.text('Pizzeria Colosseo'), findsNothing);
    expect(find.text('Ristorante Monti'), findsNothing);

    await tester.tap(find.byTooltip('Naviga').first);
    await tester.pumpAndSettle();
    expect(launcher.targets, ['Trattoria del Celio']);

    // Bagni: senza nome, si mostra quello della categoria (e il filtro li nasconde: orari non noti).
    await tester.tap(find.byKey(const Key('nearby-only-open')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('nearby-toilets')), 200, scrollable: find.descendant(of: find.byKey(const Key('nearby-categories')), matching: find.byType(Scrollable)));
    await tester.ensureVisible(find.byKey(const ValueKey('nearby-toilets')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nearby-toilets')));
    await tester.pumpAndSettle();
    expect(places.nearbyQueries.last.category, NearbyCategory.toilets);
    expect(find.text('Bagno pubblico'), findsOneWidget);

    await _tapResultAction(tester, 0, 'Aggiungi dopo “Colosseo”');
    expect(find.byKey(const Key('nearby-categories')), findsNothing);
    expect(find.text('“Bagno pubblico” aggiunto alla giornata.'), findsOneWidget);
    expect(places.places.last.name, 'Bagno pubblico');
    final stops = (await trips.get('t-roma')).days.first.stops;
    expect(stops[0].name, 'Colosseo');
    expect(stops[1].name, 'Nuovo luogo');
    await unmountApp(tester);
  });

  testWidgets('dal menu della tappa: ora di partenza dalla tappa; la posizione del telefono si legge solo se scelta', (tester) async {
    final places = FakePlacesRepository();
    var located = 0;
    await _open(tester, places: places, size: desktopSize, location: () {
      located++;
      return _inTurin();
    });
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programma').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Azioni sulla tappa').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Qui vicino'));
    await tester.pumpAndSettle();
    // Colosseo dalle 9:00 per 90 minuti: si cerca per le 10:30.
    expect(find.textContaining('Intorno a Colosseo, sabato 10 aprile alle 10:30'), findsOneWidget);
    expect(places.nearbyQueries.last.minute, 630);
    expect(located, 0);

    await tester.tap(find.text('La mia posizione'));
    await tester.pumpAndSettle();
    expect(located, 1);
    expect(find.text('Intorno a te, adesso'), findsOneWidget);
    expect(find.textContaining('non viene salvata né condivisa'), findsOneWidget);
    expect(places.nearbyQueries.last, (lat: 45.0703, lon: 7.6869, category: NearbyCategory.restaurants, date: DateTime(2027, 4, 10), minute: 570));

    // Tornando alla tappa non la si rilegge.
    await tester.tap(find.text('Colosseo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('La mia posizione'));
    await tester.pumpAndSettle();
    expect(located, 1);
    await unmountApp(tester);
  });

  testWidgets('dalla partenza della giornata (il pernottamento) si aggiunge come prima tappa', (tester) async {
    final places = FakePlacesRepository();
    final trips = FakeTripsRepository(withHotel: true);
    await _open(tester, places: places, trips: trips, size: desktopSize);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Programma').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('day-start-nearby')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Intorno a Hotel Monti'), findsOneWidget);
    expect((places.nearbyQueries.last.lat, places.nearbyQueries.last.lon), (41.8955, 12.4935));

    await _tapResultAction(tester, 0, 'Aggiungi dopo “Hotel Monti”');
    expect((await trips.get('t-roma')).days.first.stops.first.name, 'Nuovo luogo');
    await unmountApp(tester);
  });

  testWidgets('dai Luoghi: intorno a sé all\'ora del dispositivo, salva nei luoghi; permesso negato e offline', (tester) async {
    final places = FakePlacesRepository();
    await _open(tester, places: places);
    await tester.tap(find.text('Luoghi').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Qui vicino'));
    await tester.pumpAndSettle();
    expect(find.text('Intorno a te, adesso'), findsOneWidget);
    expect(places.nearbyQueries.last, (lat: 45.0703, lon: 7.6869, category: NearbyCategory.restaurants, date: DateTime(2027, 4, 10), minute: 450));
    // Fuori da un viaggio non c'è una giornata a cui aggiungere tappe.
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('nearby-result-0')), matching: find.byTooltip('Altre azioni')));
    await tester.pumpAndSettle();
    expect(find.text('Aggiungi come tappa'), findsNothing);
    await tester.tap(find.text('Salva nei luoghi'));
    await tester.pumpAndSettle();
    expect(find.text('“Trattoria del Celio” salvato nei luoghi.'), findsOneWidget);
    expect(places.places.last.name, 'Trattoria del Celio');

    // Offline: messaggio chiaro, nessuna ricerca.
    final searches = places.nearbyQueries.length;
    containerOf(tester).read(connectivityProvider.notifier).reportOffline();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nearby-cafes')));
    await tester.pumpAndSettle();
    expect(find.text('Sei offline: la ricerca dei luoghi vicini richiede la connessione.'), findsOneWidget);
    expect(places.nearbyQueries.length, searches);
    await unmountApp(tester);
  });

  testWidgets('senza permesso della posizione e con il servizio non disponibile', (tester) async {
    final places = FakePlacesRepository()..nearbyError = 'La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.';
    await _open(tester, places: places, location: () async => throw const LocationUnavailable('Permesso negato.'));
    await tester.tap(find.text('Luoghi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Qui vicino'));
    await tester.pumpAndSettle();
    expect(find.text('Permesso negato.'), findsOneWidget);
    expect(places.nearbyQueries, isEmpty);
    await tester.tap(find.byTooltip('Chiudi'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Viaggi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('today-nearby')), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('today-nearby')));
    await tester.pumpAndSettle();
    expect(find.text('La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.'), findsOneWidget);
    await unmountApp(tester);
  });
}
