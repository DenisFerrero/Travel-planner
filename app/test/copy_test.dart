import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

Future<FakeTripsRepository> openRome(WidgetTester tester, {TripRole role = TripRole.owner}) async {
  final trips = FakeTripsRepository(role: role);
  await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  return trips;
}

Future<void> openCopyTrip(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Duplica'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('duplica il viaggio da una nuova data con il nome proposto', (tester) async {
    final trips = await openRome(tester);
    await openCopyTrip(tester);

    expect(find.text('Duplica il viaggio'), findsOneWidget);
    expect(find.text('Copia di Roma in primavera'), findsOneWidget);

    // Senza data non parte.
    await tester.tap(find.byKey(const Key('copy-trip-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Scegli da quando inizia la copia.'), findsOneWidget);
    expect(trips.tripCopies, isEmpty);

    await tester.tap(find.byKey(const Key('copy-trip-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // Tre giornate come l'originale.
    expect(find.text('15–17 aprile 2027'), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-trip-submit')));
    await tester.pumpAndSettle();
    expect(trips.tripCopies, [('t-roma', 'Copia di Roma in primavera', DateTime(2027, 4, 15))]);
    expect(find.text('Duplica il viaggio'), findsNothing);
    expect(find.text('Creato «Roma in primavera»'), findsOneWidget);
  });

  testWidgets('copia le tappe di una giornata in quella successiva', (tester) async {
    final trips = await openRome(tester);

    await tester.tap(find.byTooltip('Copia la giornata'));
    await tester.pumpAndSettle();
    expect(find.text('Le 4 tappe vengono aggiunte in fondo alla giornata scelta, con le tratte e gli orari fissati.'), findsOneWidget);
    expect(find.text('Giorno 2, dom 11 apr, Vaticano e Prati'), findsOneWidget);

    await tester.tap(find.byKey(const Key('copy-day-submit')));
    await tester.pumpAndSettle();

    expect(trips.dayCopies, [('t-roma', 'd-1', 't-roma', 'd-2')]);
    expect(find.text('Tappe copiate nel giorno 2'), findsOneWidget);
  });

  testWidgets('chi può solo leggere copia le giornate nei viaggi che modifica', (tester) async {
    final trips = await openRome(tester, role: TripRole.viewer);

    await tester.tap(find.byTooltip('Copia la giornata'));
    await tester.pumpAndSettle();
    // Il viaggio aperto non si può modificare: non è tra le destinazioni.
    expect(find.text('Lisbona con gli amici'), findsNothing);
    await tester.tap(find.byKey(const Key('copy-day-trip')));
    await tester.pumpAndSettle();
    expect(find.text('Roma in primavera').hitTestable(), findsNothing);
    await tester.tap(find.text('Lisbona con gli amici').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('copy-day-submit')));
    await tester.pumpAndSettle();
    expect(trips.dayCopies.single.$3, 't-lisbona');
  });
}
