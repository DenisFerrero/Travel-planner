import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/trip_realtime.dart';
import 'package:travel_planner/features/trips/presentation/live_widgets.dart';
import 'package:travel_planner/features/trips/presentation/trip_screen.dart';

import 'fake_realtime.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

const me = Viewer(userId: 'u-admin', displayName: 'Giulia Bianchi', dayId: 'd-1');
const marco = Viewer(userId: 'u-2', displayName: 'Marco Rossi', dayId: 'd-2');

Future<void> openLive(WidgetTester tester, FakeTripRealtime realtime, {Size size = desktopSize, FakeTripsRepository? trips}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, realtime: realtime);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('entra nel viaggio e mostra chi c’è e quale giornata guarda', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me, marco]);
    await openLive(tester, realtime);

    expect(realtime.joinedTrip, 't-roma');
    expect(realtime.viewedDays, ['d-1']);
    // In testata ci sono gli altri partecipanti (non l'utente corrente); Marco è collegato e guarda il giorno 2.
    expect(find.byTooltip('Marco Rossi sta guardando il giorno 2 (dom 11 apr)'), findsOneWidget);
    expect(find.byTooltip('Anna Verdi · non collegato'), findsOneWidget);
    expect(find.byTooltip('Giulia Bianchi'), findsNothing);
    // Le sue iniziali compaiono accanto alla giornata che sta guardando.
    expect(find.descendant(of: find.byType(DayViewers), matching: find.text('MR')), findsOneWidget);

    await tester.tap(find.text('lun 12 apr'));
    await tester.pumpAndSettle();
    expect(realtime.viewedDays, ['d-1', 'd-3']);

    // Marco passa al giorno 3: la presenza si aggiorna.
    realtime.emit(const PresenceChanged('t-roma', [me, Viewer(userId: 'u-2', displayName: 'Marco Rossi', dayId: 'd-3')]));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Marco Rossi sta guardando il giorno 3 (lun 12 apr)'), findsOneWidget);
    await unmountApp(tester);
    expect(realtime.joinedTrip, isNull, reason: 'uscendo dalla schermata si lascia il viaggio');
  });

  testWidgets('le modifiche degli altri compaiono subito, con un avviso', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me, marco]);
    final trips = FakeTripsRepository();
    await openLive(tester, realtime, trips: trips);
    expect(find.text('Roma barocca'), findsNothing);

    final version = trips.remoteRenameDay('d-1', 'Roma barocca');
    realtime.emit(TripChanged('t-roma', version: version, userId: 'u-2'));
    await tester.pumpAndSettle();

    expect(find.text('Roma barocca'), findsWidgets);
    expect(find.text('Marco Rossi ha aggiornato il viaggio'), findsOneWidget);

    // L'avviso della propria modifica (già mostrata con la risposta dell'API) non fa nulla.
    ScaffoldMessenger.of(tester.element(find.byType(TripScreen))).clearSnackBars();
    await tester.pumpAndSettle();
    realtime.emit(TripChanged('t-roma', version: version, userId: 'u-admin'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('dopo una riconnessione il viaggio si ricarica', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me]);
    final trips = FakeTripsRepository();
    await openLive(tester, realtime, trips: trips);

    realtime.setStatus(RealtimeStatus.reconnecting);
    await tester.pumpAndSettle();
    expect(find.text('Riconnessione…'), findsOneWidget);

    // Mentre si era scollegati qualcuno ha modificato il viaggio: l'avviso è andato perso.
    trips.remoteRenameDay('d-1', 'Roma barocca');
    realtime
      ..setStatus(RealtimeStatus.connected)
      ..emit(const Resynced('t-roma'));
    await tester.pumpAndSettle();

    expect(find.text('Riconnessione…'), findsNothing);
    expect(find.text('Roma barocca'), findsWidgets);
  });

  testWidgets('senza connessione in tempo reale l’app funziona e lo dice', (tester) async {
    final realtime = FakeTripRealtime(status: RealtimeStatus.offline);
    await openLive(tester, realtime);

    expect(find.text('Aggiornamenti dal vivo non attivi'), findsOneWidget);
    expect(find.text('Roma antica'), findsWidgets);
  });

  testWidgets('conflitto: chi salva una tappa appena cambiata da un altro vede i dati nuovi e può riprovare', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me, marco]);
    final trips = FakeTripsRepository();
    await openLive(tester, realtime, trips: trips);

    await tester.tap(find.text('Fori Imperiali'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nome'), 'Foro Romano');
    // Nel frattempo Marco rinomina la stessa tappa (il suo avviso non è ancora arrivato).
    trips.remoteRenameStop('s-2', 'Foro di Traiano', by: 'Marco Rossi');
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect(find.text('Marco Rossi ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.'), findsOneWidget);
    // Il modulo resta aperto con il testo dell'utente; dietro c'è già il nome scelto da Marco.
    expect(find.widgetWithText(TextField, 'Foro Romano'), findsOneWidget);
    expect(find.text('Foro di Traiano'), findsOneWidget);

    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.text('Foro Romano'), findsOneWidget);
    expect(find.text('Foro di Traiano'), findsNothing);
  });

  testWidgets('se il viaggio viene eliminato si torna all’elenco', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me, marco]);
    await openLive(tester, realtime);

    realtime.emit(const TripDeleted('t-roma'));
    await tester.pumpAndSettle();
    expect(find.text('Il viaggio è stato eliminato'), findsOneWidget);

    await tester.tap(find.text('Torna ai viaggi'));
    await tester.pumpAndSettle();
    expect(find.byType(TripScreen), findsNothing);
  });

  testWidgets('chi viene tolto dai partecipanti lo scopre subito', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me]);
    await openLive(tester, realtime);

    realtime.emit(const AccessRevoked('t-roma'));
    await tester.pumpAndSettle();
    expect(find.text('Non partecipi più a questo viaggio'), findsOneWidget);
  });

  testWidgets('su mobile chi guarda una giornata compare sulla striscia', (tester) async {
    final realtime = FakeTripRealtime(viewers: [me, marco]);
    await openLive(tester, realtime, size: mobileSize);

    // Badge in testata e iniziali sull'angolo del giorno 11.
    expect(find.byTooltip('Marco Rossi sta guardando il giorno 2 (dom 11 apr)'), findsOneWidget);
    expect(find.descendant(of: find.byType(DayViewers), matching: find.text('MR')), findsNWidgets(2));
  });
}
