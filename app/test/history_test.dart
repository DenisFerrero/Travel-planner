import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/features/trips/data/history_models.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/history_sheet.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Apre il viaggio di Roma e la sua cronologia, il 2 aprile 2027 alle 18:30.
Future<void> openHistory(WidgetTester tester, {required Size size, required FakeTripsRepository trips, Brightness brightness = Brightness.light, bool open = true}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, brightness: brightness);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  if (!open) return;
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cronologia'));
  await tester.pumpAndSettle();
}

Future<void> _removeColosseo(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Azioni sulla tappa').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Rimuovi dalla giornata'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('eliminata una tappa si può annullare subito', (tester) async {
    final trips = FakeTripsRepository();
    await openHistory(tester, size: desktopSize, trips: trips, open: false);
    await _removeColosseo(tester);
    expect(find.text('“Colosseo” rimossa dalla giornata.'), findsOneWidget);
    expect((await trips.get('t-roma')).days.first.stops.first.name, 'Fori Imperiali');

    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(trips.restored, [('s-1', null)]);
    expect((await trips.get('t-roma')).days.first.stops.first.name, 'Colosseo');
  });

  testWidgets('il messaggio con Annulla se ne va da solo', (tester) async {
    await openHistory(tester, size: desktopSize, trips: FakeTripsRepository(), open: false);
    await _removeColosseo(tester);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('Annulla'), findsNothing);
  });

  testWidgets('senza rete l’eliminazione è in coda: niente Annulla', (tester) async {
    await openHistory(tester, size: desktopSize, trips: FakeTripsRepository(), open: false);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(connectivityProvider.notifier).reportOffline();
    await tester.pump();
    await _removeColosseo(tester);
    expect(find.text('“Colosseo” rimossa dalla giornata.'), findsOneWidget);
    expect(find.text('Annulla'), findsNothing);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(connectivityProvider.notifier).reportOnline();
    await tester.pumpAndSettle();
  });

  testWidgets('cronologia: chi, che cosa e quando, a pagine', (tester) async {
    final trips = FakeTripsRepository()..sampleHistory();
    await openHistory(tester, size: desktopSize, trips: trips);
    expect(find.text('Tappa eliminata: Galleria Borghese'), findsOneWidget);
    expect(find.text('Marco Rossi, 18:12'), findsOneWidget);
    expect(find.text('Tu, 17:55'), findsOneWidget);
    expect(find.text('Giornate scambiate: sab 10 apr, dom 11 apr'), findsOneWidget);
    expect(find.text('venerdì 2 aprile'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('history-more')), 200,
        scrollable: find.descendant(of: find.byKey(const Key('history-list')), matching: find.byType(Scrollable)));
    await tester.tap(find.byKey(const Key('history-more')));
    await tester.pumpAndSettle();
    expect(trips.historyRequests, [null, 12]);
    expect(find.text('Dati del viaggio modificati', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('history-more'), skipOffstage: false), findsNothing);
  });

  testWidgets('recupera una tappa; se la giornata non c’è più si sceglie dove', (tester) async {
    final trips = FakeTripsRepository()..sampleHistory();
    await openHistory(tester, size: mobileSize, trips: trips);
    await tester.tap(find.text('Tappe eliminate'));
    await tester.pumpAndSettle();
    expect(find.text('Si recupera ancora per un giorno'), findsOneWidget);
    expect(find.text('Eliminata da te, gio 4 mar, 10:00'), findsOneWidget);
    expect(find.text('La sua giornata non c’è più'), findsOneWidget);

    await tester.tap(find.byKey(const Key('restore-x-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('restore-x-1')), findsNothing);

    await tester.tap(find.byKey(const Key('restore-x-2')));
    await tester.pumpAndSettle();
    expect(find.text('In quale giornata?'), findsOneWidget);
    await tester.tap(find.textContaining('lunedì 12 aprile'));
    await tester.pumpAndSettle();
    expect(trips.restored, [('x-1', null), ('x-2', 'd-3')]);
    expect(find.text('Nessuna tappa eliminata negli ultimi 30 giorni.'), findsOneWidget);
  });

  testWidgets('un recupero non riuscito dice perché; chi può solo vedere non ha il pulsante', (tester) async {
    final trips = FakeTripsRepository()
      ..sampleHistory()
      ..restoreError = ApiException('La tappa è già stata recuperata.', statusCode: 409);
    await openHistory(tester, size: desktopSize, trips: trips);
    await tester.tap(find.text('Tappe eliminate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('restore-x-1')));
    await tester.pumpAndSettle();
    expect(find.text('La tappa è già stata recuperata.'), findsOneWidget);

    await unmountApp(tester);
    trips.role = TripRole.viewer;
    await openHistory(tester, size: desktopSize, trips: trips);
    await tester.tap(find.text('Tappe eliminate'));
    await tester.pumpAndSettle();
    expect(find.text('Galleria Borghese'), findsOneWidget);
    expect(find.byKey(const Key('restore-x-1')), findsNothing);
  });

  test('voci sconosciute o senza nome restano leggibili', () {
    final entry = HistoryEntry.fromJson({'version': 3, 'at': '2027-04-09T16:12:00Z', 'userId': 'u', 'userName': null, 'kind': 'Nuova', 'action': 'Altra', 'subject': null, 'dates': <Object>[], 'count': 1});
    expect((entry.kind, entry.action), (HistoryKind.other, HistoryAction.modified));
    expect(historyText(entry), 'Viaggio modificato');
    final journey = HistoryEntry.fromJson({'version': 3, 'at': '2027-04-09T16:12:00Z', 'userId': 'u', 'kind': 'JourneyDefaults', 'action': 'Modified'});
    expect(journey.kind, HistoryKind.journeyDefaults);
  });
}
