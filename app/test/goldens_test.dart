@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/main.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Riferimenti grafici per desktop e mobile. Rigenerarli con `flutter test --update-goldens test/goldens_test.dart`.
void main() {
  setUpAll(loadAppFonts);

  const sizes = {'desktop': desktopSize, 'mobile': mobileSize};

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('login email - $name', (tester) async {
      await pumpApp(tester, size: size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/login_email_$name.png'));
    });

    testWidgets('login codice con errore - $name', (tester) async {
      await pumpApp(tester, size: size);
      await tester.enterText(find.byKey(const Key('email-field')), 'giulia@example.com');
      await tester.tap(find.text('Invia codice'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('code-field')), '111111');
      await tester.pumpAndSettle();

      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/login_code_error_$name.png'));
      await unmountApp(tester);
    });

    testWidgets('viaggi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trips_$name.png'));
    });

    testWidgets('viaggi vuoto - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(empty: true));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trips_empty_$name.png'));
    });

    testWidgets('nuovo viaggio - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.byTooltip('Nuovo viaggio').evaluate().isNotEmpty ? find.byTooltip('Nuovo viaggio') : find.text('Nuovo viaggio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('trip-name-field')), 'Weekend a Torino');
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_form_$name.png'));
    });

    testWidgets('giornata - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_$name.png'));
    });

    testWidgets('giornata con ritardo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '11' : 'dom 11 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_late_$name.png'));
    });

    testWidgets('giornata libera - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '12' : 'lun 12 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_empty_$name.png'));
    });

    testWidgets('aggiungi tappa - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ReorderableListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aggiungi tappa'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/add_stop_$name.png'));
    });

    testWidgets('modifica tappa - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trattoria da Enzo'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/edit_stop_$name.png'));
    });

    testWidgets('partecipanti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      if (size == mobileSize) {
        await tester.tap(find.byTooltip('Altre azioni'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Partecipanti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/members_$name.png'));
    });

    testWidgets('luoghi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Luoghi'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/places_$name.png'));
    });

    testWidgets('utenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Utenti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/admin_users_$name.png'));
    });

    testWidgets('aggiungi utente - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Utenti'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Aggiungi utente').evaluate().isNotEmpty ? find.byTooltip('Aggiungi utente') : find.text('Aggiungi utente'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/add_user_$name.png'));
    });

    testWidgets('account - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_$name.png'));
    });
  }
}
