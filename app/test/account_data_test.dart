import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/auth/presentation/login_screen.dart';
import 'package:travel_planner/features/home/account_data_repository.dart';
import 'package:travel_planner/features/notifications/application/notification_texts.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/trips/data/budget_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'budget_test.dart' show FakeDocumentsPlatform;
import 'fakes_notifications.dart' show notificationsNow;
import 'helpers.dart';

Future<void> openAccount(WidgetTester tester) async {
  await tester.tap(find.text('Account'));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Anteprima di un account senza viaggi.
const marcoPreview = AccountDeletionPreview(displayName: 'Marco Rossi', email: 'marco.rossi@example.com');

FilledButton deleteButton(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('delete-account')));

void main() {
  test('chi ha eliminato l\'account ha il nome tradotto e non è un ex partecipante con il suo nome', () {
    final person = PersonRef.fromJson({'userId': 'u-9', 'displayName': 'Account eliminato', 'isMember': false, 'deleted': true});
    expect(person.displayName, 'Account eliminato');
    expect(person.firstName, 'Account eliminato');
    expect(person.isFormer, isFalse);
    final former = PersonRef.fromJson({'userId': 'u-8', 'displayName': 'Luca Neri', 'isMember': false});
    expect((former.isFormer, former.firstName), (true, 'Luca'));
  });

  test('una notifica di chi ha poi eliminato l\'account dice "Account eliminato"', () {
    final n = AppNotification(
      id: 'n-1', kind: NotificationKind.tripChanged, tripId: 't-roma', tripName: 'Roma in primavera', actorName: '',
      count: 2, createdAt: notificationsNow, read: false,
    );
    expect(notificationText(n), startsWith('Account eliminato'));
  });

  testWidgets('esporta i miei dati: spiega l\'archivio e lo apre nel browser', (tester) async {
    final accountData = FakeAccountDataRepository();
    final platform = FakeDocumentsPlatform(null);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), accountData: accountData,
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openAccount(tester);

    await tapVisible(tester, find.byKey(const Key('account-export')));
    expect(find.textContaining('Un archivio ZIP'), findsOneWidget);
    await tester.tap(find.text('Scarica'));
    await tester.pumpAndSettle();
    expect(accountData.exports, ['link']);
    expect(platform.opened.single.path, '/api/me/export/u-admin');
  });

  testWidgets('eliminare il proprio account: cosa succede, il nome per conferma, poi si esce', (tester) async {
    final accountData = FakeAccountDataRepository();
    final storage = FakeTokenStorage('refresh');
    await pumpApp(tester, size: desktopSize, storage: storage, accountData: accountData);
    await openAccount(tester);

    await tapVisible(tester, find.byKey(const Key('account-delete')));
    expect(find.text('Eliminare l\'account?'), findsOneWidget);
    expect(find.text('•  Weekend a Torino'), findsOneWidget);
    expect(find.text('•  Roma in primavera'), findsOneWidget);
    expect(find.text('a Marco Rossi'), findsOneWidget);
    expect(find.text('•  Lisbona'), findsOneWidget);
    expect(find.text('•  Roma in primavera: 43,20 €'), findsOneWidget);
    expect(find.textContaining('le 12 foto caricate'), findsOneWidget);
    expect(find.textContaining('I 7 luoghi salvati'), findsOneWidget);
    expect(find.textContaining('L\'utente di Authelia non si elimina'), findsOneWidget);

    // Il viaggio passa ad Anna invece che a Marco; le foto si eliminano.
    await tapVisible(tester, find.byKey(const Key('new-owner-t-roma')));
    await tester.tap(find.text('a Anna Verdi').last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('delete-photos')));
    expect(find.textContaining('cestino di Immich'), findsOneWidget);

    expect(deleteButton(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('delete-confirmation')), 'Giulia');
    await tester.pump();
    expect(deleteButton(tester).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('delete-confirmation')), ' giulia bianchi ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();

    final request = accountData.deleted.single;
    expect((request.user, request.confirmation, request.deletePhotos), ('me', 'giulia bianchi', true));
    expect(request.newOwners, {'t-roma': 'u-3'});
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(storage.token, isNull);
  });

  testWidgets('l\'amministratore elimina l\'account di un altro, non il proprio', (tester) async {
    final accountData = FakeAccountDataRepository(preview: marcoPreview);
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), accountData: accountData);
    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('delete-u-admin')), findsNothing);
    await tapVisible(tester, find.byKey(const Key('delete-u-2')));
    expect(find.text('Eliminare l\'account di Marco Rossi?'), findsOneWidget);
    expect(find.textContaining('Account marco.rossi@example.com'), findsOneWidget);
    expect(find.textContaining('toglilo dal gruppo travel-planner'), findsOneWidget);
    // Niente viaggi né foto: solo i dati personali.
    expect(find.byKey(const Key('delete-photos')), findsNothing);

    await tester.enterText(find.byKey(const Key('delete-confirmation')), 'Marco Rossi');
    await tester.pump();
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    expect(accountData.deleted.single.user, 'u-2');
    expect(find.text('Account di Marco Rossi eliminato.'), findsOneWidget);
    // L'amministratore resta dentro.
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('eliminando un account bloccato si avvisa che il blocco resta', (tester) async {
    final accountData = FakeAccountDataRepository(
        preview: const AccountDeletionPreview(displayName: 'Marco Rossi', email: 'marco.rossi@example.com', blocked: true));
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), accountData: accountData);
    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('delete-u-2')));
    expect(find.textContaining('resta bloccato'), findsOneWidget);
    expect(find.textContaining('toglilo dal gruppo'), findsNothing);
  });
}
