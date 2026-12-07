import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/day_map.dart';
import 'package:travel_planner/features/trips/presentation/route_editor.dart';
import 'package:travel_planner/features/trips/presentation/trip_screen.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

Future<void> openRomeTrip(WidgetTester tester, {Size size = desktopSize, FakeTripsRepository? trips, FakePlacesRepository? places}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, places: places);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
}

/// Scorre la giornata finché [finder] è visibile (le tratte allungano l'elenco).
Future<void> scrollDayTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first,
  );
  // scrollUntilVisible si ferma quando l'elemento entra appena nello schermo.
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

List<String> stopNames(WidgetTester tester) => [
      for (final e in find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Text)).evaluate())
        if ((e.widget as Text).style?.fontSize == 20) (e.widget as Text).data!,
    ];

void main() {
  testWidgets('elenco viaggi e apertura della giornata con orari calcolati', (tester) async {
    await openRomeTrip(tester, size: tallDesktopSize);

    expect(find.byType(TripScreen), findsOneWidget);
    expect(find.text('Roma antica'), findsWidgets);
    expect(stopNames(tester), ['Colosseo', 'Fori Imperiali', 'Trattoria da Enzo', 'Pantheon']);
    // Pranzo fissato alle 13:00: con 11 + 14 minuti a piedi si arriva alle 11:55, restano 65 minuti liberi.
    expect(find.text('13:00'), findsWidgets);
    expect(find.text('1 h 05 liberi prima di questa tappa'), findsOneWidget);
    expect(find.text('Fine prevista 15:18'), findsOneWidget);
  });

  testWidgets('la seconda giornata segnala un orario fisso non rispettato', (tester) async {
    await openRomeTrip(tester);

    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();

    expect(find.text('Vaticano e Prati'), findsWidgets);
    expect(find.text('Arrivo 42 min dopo l’orario fissato'), findsOneWidget);
    expect(find.text('1 orario non rispettato'), findsOneWidget);
  });

  testWidgets('aggiunge una tappa da un luogo salvato', (tester) async {
    await openRomeTrip(tester);

    await scrollDayTo(tester, find.text('Aggiungi tappa'));
    await tester.tap(find.text('Aggiungi tappa'));
    await tester.pumpAndSettle();
    expect(find.text('Musei Vaticani'), findsOneWidget);
    // Colosseo, trattoria e Pantheon sono già nella giornata.
    expect(find.textContaining('Già in questa giornata'), findsNWidgets(3));

    await tester.tap(find.text('Terrazza del Pincio'));
    await tester.pumpAndSettle();

    expect(stopNames(tester).last, 'Terrazza del Pincio');
  });

  testWidgets('aggiunge una tappa cercandola sulla mappa e la salva tra i luoghi', (tester) async {
    final places = FakePlacesRepository();
    await openRomeTrip(tester, places: places);

    await scrollDayTo(tester, find.text('Aggiungi tappa'));
    await tester.tap(find.text('Aggiungi tappa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerca nuovi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('stop-search-field')), 'trevi');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fontana di Trevi'));
    await tester.pumpAndSettle();

    expect(places.places.any((p) => p.name == 'Fontana di Trevi'), isTrue);
    expect(find.byType(TripScreen), findsOneWidget);
  });

  testWidgets('sposta una tappa in un altra giornata dal menu', (tester) async {
    await openRomeTrip(tester);

    await scrollDayTo(tester, find.text('Aggiungi tappa'));
    await tester.tap(find.byTooltip('Azioni sulla tappa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sposta in un’altra giornata'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('lunedì 12 aprile'));
    await tester.pumpAndSettle();

    expect(stopNames(tester), ['Colosseo', 'Fori Imperiali', 'Trattoria da Enzo']);
    expect(find.textContaining('spostata a lunedì 12 aprile'), findsOneWidget);
  });

  testWidgets('modifica durata e orario fisso di una tappa', (tester) async {
    await openRomeTrip(tester);

    await tester.tap(find.text('Fori Imperiali'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 h').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 h').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    // Con due ore ai Fori e 14 minuti a piedi si arriva alla trattoria alle 12:55, ancora in anticipo.
    expect(find.text('5 min liberi prima di questa tappa'), findsOneWidget);
  });

  testWidgets('chi ha accesso in sola lettura non può modificare', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(role: TripRole.viewer));

    expect(find.text('Sola lettura'), findsOneWidget);
    expect(find.text('Aggiungi tappa'), findsNothing);
    expect(find.byTooltip('Modifica giornata'), findsNothing);
    // Dal menu della tappa solo le indicazioni.
    await tester.tap(find.byTooltip('Azioni sulla tappa').first);
    await tester.pumpAndSettle();
    expect(find.text('Naviga'), findsOneWidget);
    expect(find.text('Modifica'), findsNothing);
    expect(find.text('Rimuovi dalla giornata'), findsNothing);
  });

  testWidgets('il proprietario aggiunge un partecipante; email senza account rifiutata', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);

    await tester.tap(find.text('Partecipanti'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('member-email-field')), 'sconosciuto@altrove.it');
    await tester.tap(find.text('Aggiungi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('entrare almeno una volta'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('member-email-field')), 'luca@example.com');
    await tester.tap(find.text('Aggiungi'));
    await tester.pumpAndSettle();
    expect(trips.members.map((m) => m.email), contains('luca@example.com'));
    expect(find.text('luca@example.com'), findsOneWidget);
  });

  testWidgets('nuovo viaggio: senza nome e date non si crea', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(empty: true));

    expect(find.text('Nessun viaggio in programma'), findsOneWidget);
    await tester.tap(find.text('Nuovo viaggio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crea viaggio'));
    await tester.pumpAndSettle();
    expect(find.text('Dai un nome al viaggio.'), findsOneWidget);
    expect(find.text('Scegli le date di inizio e fine.'), findsOneWidget);
  });

  testWidgets('le tratte compaiono tra le tappe e il mezzo si cambia dal dettaglio', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, size: tallDesktopSize, trips: trips);

    // Colosseo → Fori Imperiali a piedi (mezzo della giornata), Enzo → Pantheon con i mezzi.
    expect(find.textContaining('a piedi'), findsWidgets);
    expect(find.text('Di base a piedi'), findsOneWidget);
    expect(find.textContaining('Tram 8'), findsOneWidget);

    await tester.tap(find.textContaining('a piedi').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Colosseo – Fori Imperiali'), findsOneWidget);
    expect(find.text('Percorsi possibili'), findsOneWidget);

    await tester.tap(find.text('Bici'));
    await tester.pumpAndSettle();
    expect((await trips.get('t-roma')).days.first.stops[1].leg!.mode, TravelMode.bike);
    expect(find.textContaining('Usa il mezzo della giornata'), findsOneWidget);

    // Seconda alternativa.
    await tester.tap(find.text('Via Petroselli'));
    await tester.pumpAndSettle();
    expect((await trips.get('t-roma')).days.first.stops[1].leg!.optionIndex, 1);

    await tester.tap(find.textContaining('Usa il mezzo della giornata'));
    await tester.pumpAndSettle();
    final leg = (await trips.get('t-roma')).days.first.stops[1].leg!;
    expect(leg.mode, TravelMode.walk);
    expect(leg.isDefaultMode, isTrue);
  });

  testWidgets('itinerario con i mezzi: linee, fermate e crediti dei dati', (tester) async {
    await openRomeTrip(tester);
    await scrollDayTo(tester, find.textContaining('Tram 8'));
    await tester.tap(find.textContaining('Tram 8'));
    await tester.pumpAndSettle();

    expect(find.text('Come arrivare'), findsOneWidget);
    expect(find.text('Tram 8 verso Piazza Venezia'), findsOneWidget);
    expect(find.text('Sali a Belli, scendi a Arenula/Cairoli'), findsOneWidget);
    expect(find.textContaining('Roma Mobilità'), findsWidgets);
  });

  testWidgets('senza servizi di percorso le tratte sono stime spiegate', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(estimateReason: 'disabled'));

    expect(find.textContaining('stima'), findsWidgets);
    expect(find.textContaining('(stimati)'), findsOneWidget);
    await tester.tap(find.textContaining('a piedi').at(1));
    await tester.pumpAndSettle();
    expect(find.textContaining('non è attivo sul server'), findsOneWidget);
  });

  testWidgets('C-533: una tratta a piedi verso un’altra città si segnala nella tratta e nella giornata', (tester) async {
    final trips = FakeTripsRepository(estimateReason: 'unavailable')
      ..addStopAt(const Place(id: 'p-milano', name: 'Duomo di Milano', latitude: 45.4642, longitude: 9.1900, category: PlaceCategory.sight));
    await openRomeTrip(tester, trips: trips);

    final day = (await trips.get('t-roma')).days.first;
    expect([for (final s in day.stops) s.leg?.tooFar], [null, false, false, false, true]);
    expect(find.text('1 tratta troppo lunga per il mezzo'), findsOneWidget);
    await scrollDayTo(tester, find.byKey(const Key('leg-too-far')));
    expect(find.text('Troppo lontano a piedi: cambia mezzo o aggiungi uno spostamento'), findsOneWidget);

    // In bici il limite è più alto, ma Milano resta troppo lontana; in auto nessun avviso.
    expect(Leg.walkLimitMeters < Leg.bikeLimitMeters, isTrue);
    Leg leg(TravelMode mode, int meters) => Leg(mode: mode, isDefaultMode: true, source: 'estimate', durationMinutes: 1, distanceMeters: meters, optionIndex: 0, options: const [], path: const []);
    expect([leg(TravelMode.walk, 30000).tooFar, leg(TravelMode.walk, 30001).tooFar, leg(TravelMode.bike, 100000).tooFar, leg(TravelMode.bike, 150001).tooFar, leg(TravelMode.car, 600000).tooFar],
        [false, true, false, true, false]);
  });

  testWidgets('il mezzo predefinito si imposta dalla giornata', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);
    await tester.tap(find.byTooltip('Modifica giornata'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A piedi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect(find.text('Di base in auto'), findsOneWidget);
    final day = (await trips.get('t-roma')).days.first;
    expect(day.stops[1].leg!.mode, TravelMode.car);
    // La tratta con un mezzo scelto resta con i mezzi.
    expect(day.stops[3].leg!.mode, TravelMode.transit);
  });

  testWidgets('su mobile la mappa si apre dal pulsante', (tester) async {
    await openRomeTrip(tester, size: mobileSize);
    expect(find.byType(DayMap), findsNothing);
    await tester.tap(find.text('Mappa'));
    await tester.pumpAndSettle();
    expect(find.byType(DayMap), findsOneWidget);
    await tester.tap(find.text('Tappe'));
    await tester.pumpAndSettle();
    expect(find.byType(DayMap), findsNothing);
  });

  testWidgets('su desktop largo mappa e tappe sono affiancate', (tester) async {
    await openRomeTrip(tester);
    expect(find.byType(DayMap), findsOneWidget);
    expect(find.text('Mappa'), findsNothing);
  });

  testWidgets('punti di passaggio: si aggiungono toccando la mappa e si tolgono toccandoli', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);
    await tester.tap(find.textContaining('a piedi').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scegli le strade sulla mappa'));
    await tester.pumpAndSettle();

    final map = find.byType(FlutterMap).last;
    await tester.tapAt(tester.getCenter(map) + const Offset(40, -60));
    // La mappa attende il tempo del doppio tocco prima di riconoscere il tocco singolo.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    var leg = (await trips.get('t-roma')).days.first.stops[1].leg!;
    expect(leg.via, hasLength(1));
    expect(leg.options.single.summary, 'Via del Corso');
    expect(find.textContaining('Tocca un punto bianco'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('waypoint-0')));
    await tester.pumpAndSettle();
    leg = (await trips.get('t-roma')).days.first.stops[1].leg!;
    expect(leg.via, isEmpty);
    expect(leg.options, hasLength(2));

    await tester.tap(find.text('Fatto'));
    await tester.pumpAndSettle();
    expect(find.text('Scegli le strade sulla mappa'), findsOneWidget);
  });

  test('il nuovo punto si inserisce dove allunga meno il percorso', () {
    final from = [0.0, 0.0], to = [0.0, 10.0];
    final via = [[0.0, 3.0], [0.0, 7.0]];
    expect(insertionIndex(from, via, to, [0.5, 1.0]), 0);
    expect(insertionIndex(from, via, to, [0.5, 5.0]), 1);
    expect(insertionIndex(from, via, to, [0.5, 9.0]), 2);
  });

  testWidgets('orari di apertura: avviso se il luogo è chiuso o chiude durante la visita', (tester) async {
    await openRomeTrip(tester);
    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();
    expect(find.text('Chiuso in questo giorno'), findsOneWidget);
    expect(find.text('1 tappa fuori orario di apertura'), findsOneWidget);

    await tester.tap(find.text('sab 10 apr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fori Imperiali'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('opening-hours-field')), 'Mo-Su 09:00-11:00');
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.text('Chiude alle 11:00, prima della fine della visita'), findsOneWidget);
  });

  testWidgets('ottimizza l’ordine: proposta, confronto e applicazione', (tester) async {
    final trips = FakeTripsRepository();
    // I Fori Imperiali in fondo: tornare indietro dal Pantheon allunga il giro.
    await trips.moveStop('t-roma', 's-2', position: 3);
    await openRomeTrip(tester, size: tallDesktopSize, trips: trips);
    expect(stopNames(tester), ['Colosseo', 'Trattoria da Enzo', 'Pantheon', 'Fori Imperiali']);

    await tester.tap(find.text('Ottimizza l’ordine'));
    await tester.pumpAndSettle();
    expect(find.text('Ordine proposto'), findsOneWidget);
    expect(find.text('In movimento'), findsOneWidget);
    expect(find.text('prima era la 4ª'), findsOneWidget);

    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();
    expect(stopNames(tester), ['Colosseo', 'Fori Imperiali', 'Trattoria da Enzo', 'Pantheon']);
    expect(find.textContaining('Nuovo ordine applicato'), findsOneWidget);
  });

  testWidgets('ottimizza l’ordine: già il migliore e opzioni di partenza e arrivo', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);
    await tester.tap(find.text('Ottimizza l’ordine'));
    await tester.pumpAndSettle();
    expect(find.text('L’ordine attuale è già il migliore trovato.'), findsOneWidget);
    expect(find.text('Applica'), findsNothing);

    await tester.tap(find.text('Finisci a Pantheon'));
    await tester.pumpAndSettle();
    expect(trips.optimizeCalls, 2);
    await tester.tap(find.text('Chiudi'));
    await tester.pumpAndSettle();
    expect(find.text('Ordine attuale'), findsNothing);
  });

  testWidgets('chi può solo vedere non ha l’ottimizzazione; servono almeno tre tappe', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(role: TripRole.viewer));
    expect(find.text('Ottimizza l’ordine'), findsNothing);
  });

  testWidgets('pernottamento: partenza e arrivo consigliati con le tratte da e per l’hotel', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true));

    expect(find.byKey(const ValueKey('day-start-row')), findsOneWidget);
    expect(find.text('Partenza'), findsOneWidget);
    expect(find.text('Hotel Monti'), findsWidgets);
    expect(find.text('Consigliato dai pernottamenti'), findsWidgets);
    // Dall'hotel al Colosseo si cammina: la prima visita non inizia più alle 09:00.
    expect(find.text('09:00'), findsOneWidget);
    expect(find.textContaining('Arrivo previsto'), findsOneWidget);
    await scrollDayTo(tester, find.byKey(const ValueKey('day-end-row')));
    expect(find.text('Arrivo'), findsOneWidget);
  });

  testWidgets('aggiunge un pernottamento scegliendo il luogo e le notti', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);
    expect(find.byKey(const ValueKey('day-start-row')), findsNothing);

    await tester.tap(find.text('Indica dove dormi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiungi pernottamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lodging-place')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terrazza del Pincio'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Terrazza del Pincio'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lodging-nights-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    expect(find.text('Partenza lunedì 12 aprile'), findsOneWidget);
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    // Nell'elenco dei pernottamenti e nella colonna delle giornate.
    expect(find.text('2 notti, da sab 10 apr a lun 12 apr'), findsWidgets);
    await tester.tap(find.byTooltip('Chiudi'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('day-start-row')), findsOneWidget);
  });

  testWidgets('le notti di due pernottamenti non possono sovrapporsi', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true));
    await tester.tap(find.text('Gestisci'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiungi pernottamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lodging-place')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantheon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.textContaining('si sovrappongono'), findsOneWidget);
  });

  testWidgets('la giornata può partire da un altro punto o da nessuno', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true));
    await tester.tap(find.byTooltip('Modifica giornata'));
    await tester.pumpAndSettle();
    expect(find.text('Consigliato: Hotel Monti'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('day-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nessuno: dalla prima all’ultima tappa').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-end')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Un altro punto…').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terrazza del Pincio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('day-start-row')), findsNothing);
    expect(find.text('Fine prevista 15:18'), findsNothing);
    await scrollDayTo(tester, find.byKey(const ValueKey('day-end-row')));
    expect(find.text('Punto scelto'), findsOneWidget);
  });

  testWidgets('l’ottimizzazione parte e arriva all’hotel', (tester) async {
    await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true));
    await tester.tap(find.text('Ottimizza l’ordine'));
    await tester.pumpAndSettle();
    expect(find.text('Parti da Hotel Monti'), findsOneWidget);
    expect(find.text('Arrivi a Hotel Monti'), findsOneWidget);
    expect(find.text('Parti da Colosseo'), findsNothing);
  });
}
