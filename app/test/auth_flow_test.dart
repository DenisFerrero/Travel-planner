import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/admin/admin_users_screen.dart';
import 'package:travel_planner/features/auth/presentation/login_screen.dart';
import 'package:travel_planner/features/trips/presentation/trips_screen.dart';

import 'helpers.dart';

void main() {
  testWidgets('senza sessione salvata mostra il login', (tester) async {
    await pumpApp(tester, size: mobileSize);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Accedi'), findsOneWidget);
  });

  testWidgets('con refresh token salvato riprende la sessione', (tester) async {
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'));

    expect(find.byType(TripsScreen), findsOneWidget);
  });

  testWidgets('email non valida mostra un errore e non invia il codice', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, size: mobileSize, auth: auth);

    await tester.enterText(find.byKey(const Key('email-field')), 'mario');
    await tester.tap(find.text('Invia codice'));
    await tester.pump();

    expect(find.textContaining('indirizzo email valido'), findsOneWidget);
    expect(auth.requestedEmails, isEmpty);
  });

  testWidgets('login completo: email, codice errato, codice corretto', (tester) async {
    final auth = FakeAuthRepository(validCode: '424242');
    final storage = FakeTokenStorage();
    await pumpApp(tester, size: mobileSize, auth: auth, storage: storage);

    await tester.enterText(find.byKey(const Key('email-field')), '  Mario@Example.com ');
    await tester.tap(find.text('Invia codice'));
    await tester.pumpAndSettle();

    expect(auth.requestedEmails, ['mario@example.com']);
    expect(find.text('Controlla la posta'), findsOneWidget);
    expect(find.text('Nuovo codice tra 60 s'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code-field')), '111111');
    await tester.pumpAndSettle();
    expect(find.text('Codice non valido o scaduto.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code-field')), '424242');
    await tester.pumpAndSettle();
    expect(find.byType(TripsScreen), findsOneWidget);
    expect(storage.token, 'refresh');

    await unmountApp(tester);
  });

  testWidgets("l'utente non amministratore non vede la gestione utenti", (tester) async {
    await pumpApp(tester, size: desktopSize, auth: FakeAuthRepository(user: plainUser), storage: FakeTokenStorage('refresh'));

    expect(find.text('Utenti'), findsNothing);
    expect(find.text('Account'), findsOneWidget);
  });

  testWidgets("l'amministratore aggiunge un utente e vede l'errore sui duplicati", (tester) async {
    final users = FakeAdminUsersRepository();
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), adminUsers: users);

    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminUsersScreen), findsOneWidget);

    await tester.tap(find.text('Aggiungi utente').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'marco.rossi@example.com');
    await tester.tap(find.widgetWithText(FilledButton, 'Aggiungi utente').last);
    await tester.pumpAndSettle();
    expect(find.text('Esiste già un account con questa email.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'sara@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Nome (facoltativo)'), 'Sara Galli');
    await tester.tap(find.widgetWithText(FilledButton, 'Aggiungi utente').last);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Sara Galli'), findsOneWidget);
  });

  testWidgets('logout riporta al login e cancella il token', (tester) async {
    final storage = FakeTokenStorage('refresh');
    await pumpApp(tester, size: mobileSize, storage: storage);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(storage.token, isNull);
  });
}
