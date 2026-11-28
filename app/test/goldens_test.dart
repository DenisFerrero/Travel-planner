@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/main.dart';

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
