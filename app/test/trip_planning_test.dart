import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/trip_screen.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

Future<void> openRomeTrip(WidgetTester tester, {Size size = desktopSize, FakeTripsRepository? trips, FakePlacesRepository? places}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, places: places);
  await tester.tap(find.text('Roma in primavera'));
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
    // Pranzo fissato alle 13:00: si arriva prima e restano 90 minuti liberi.
    expect(find.text('13:00'), findsWidgets);
    expect(find.text('1 h 30 liberi prima di questa tappa'), findsOneWidget);
    expect(find.text('Fine prevista 15:00'), findsOneWidget);
  });

  testWidgets('la seconda giornata segnala un orario fisso non rispettato', (tester) async {
    await openRomeTrip(tester);

    await tester.tap(find.text('dom 11 apr'));
    await tester.pumpAndSettle();

    expect(find.text('Vaticano e Prati'), findsWidgets);
    expect(find.text('Arrivo 30 min dopo l’orario fissato'), findsOneWidget);
    expect(find.text('1 orario non rispettato'), findsOneWidget);
  });

  testWidgets('aggiunge una tappa da un luogo salvato', (tester) async {
    await openRomeTrip(tester);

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

    await tester.tap(find.byTooltip('Azioni sulla tappa').at(3));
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

    // Con due ore ai Fori si arriva alla trattoria alle 12:30, ancora in anticipo.
    expect(find.text('30 min liberi prima di questa tappa'), findsOneWidget);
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
}
