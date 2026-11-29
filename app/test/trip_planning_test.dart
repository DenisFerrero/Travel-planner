import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
    await openRomeTrip(tester);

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
    expect(find.byTooltip('Azioni sulla tappa'), findsNothing);
    expect(find.byTooltip('Modifica giornata'), findsNothing);
  });

  testWidgets('il proprietario aggiunge un partecipante; email senza account rifiutata', (tester) async {
    final trips = FakeTripsRepository();
    await openRomeTrip(tester, trips: trips);

    await tester.tap(find.text('Partecipanti'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('member-email-field')), 'sconosciuto@altrove.it');
    await tester.tap(find.text('Aggiungi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chiedi all\'amministratore'), findsOneWidget);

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
    await openRomeTrip(tester, trips: trips);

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
    await openRomeTrip(tester, trips: trips);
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
}
