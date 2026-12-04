import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/notifications/application/notification_texts.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';

import 'fake_realtime.dart';
import 'fakes_notifications.dart';
import 'helpers.dart';

Finder badge(String count) => find.descendant(of: find.byType(Badge), matching: find.text(count));

void main() {
  testWidgets('il numero delle non lette compare sulla navigazione e toccando una notifica si apre il viaggio', (tester) async {
    final notifications = FakeNotificationsRepository(sample: true);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), notifications: notifications);
    expect(badge('2'), findsOneWidget);

    await tester.tap(find.text('Notifiche'));
    await tester.pumpAndSettle();
    expect(find.text('Anna Verdi ha fatto 3 modifiche al programma'), findsOneWidget);
    expect(find.text('Marco Rossi ha aggiunto la spesa “Cena a Trastevere” (86,40 €)'), findsOneWidget);
    expect(find.text('Roma in primavera · 12 min fa'), findsOneWidget);
    expect(find.text('Roma in primavera · ieri, 21:05'), findsOneWidget);
    expect(find.byKey(const Key('unread-dot')), findsNWidgets(2));

    await tester.tap(find.text('Anna Verdi ha fatto 3 modifiche al programma'));
    await tester.pumpAndSettle();
    expect(notifications.readRequests.first.ids, ['n-1']);
    // Nel viaggio aperto anche le altre sue notifiche diventano lette.
    expect(find.text('Roma antica'), findsWidgets);
    expect(notifications.readRequests.last.tripId, 't-roma');
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('aprendo il viaggio le sue notifiche diventano lette anche se il numero non era ancora aggiornato', (tester) async {
    // Come aprendo l'app da una notifica del telefono: il server ha notifiche nuove che l'app non ha ancora contato.
    final notifications = FakeNotificationsRepository();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), notifications: notifications);
    expect(find.byType(Badge), findsNothing);
    notifications.items.addAll(FakeNotificationsRepository(sample: true).items);

    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    expect(notifications.readRequests.single.tripId, 't-roma');
    expect(notifications.items.where((n) => !n.read), isEmpty);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('l’avviso di pioggia dice quando e apre la giornata', (tester) async {
    AppNotification rain(DateTime createdAt) => AppNotification(
          id: 'n-rain', kind: NotificationKind.rainExpected, tripId: 't-roma', tripName: 'Roma in primavera', actorName: '',
          subject: '2027-04-11', detail: '14:00', amountCents: 8500, count: 1, createdAt: createdAt, read: false,
        );
    final notifications = FakeNotificationsRepository()..items.add(rain(notificationsNow));
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), notifications: notifications);

    // La sera prima è "domani", la mattina stessa "oggi".
    expect(notificationText(rain(DateTime(2027, 4, 10, 19))), 'Pioggia prevista domani dalle 14:00: 1 tappa all’aperto');
    expect(notificationText(rain(DateTime(2027, 4, 11, 7, 30))), 'Pioggia prevista oggi dalle 14:00: 1 tappa all’aperto');

    await tester.tap(find.text('Notifiche'));
    await tester.pumpAndSettle();
    expect(find.text('Pioggia prevista dom 11 apr dalle 14:00: 1 tappa all’aperto'), findsOneWidget);
    expect(find.byIcon(Icons.umbrella_outlined), findsOneWidget);

    await tester.tap(find.text('Pioggia prevista dom 11 apr dalle 14:00: 1 tappa all’aperto'));
    await tester.pumpAndSettle();
    expect(find.text('Vaticano e Prati'), findsWidgets);
  });

  test('M50: il promemoria dei conti dice chi deve a chi, come il server', () {
    AppNotification debt(int cents, int count, String? subject) => AppNotification(
          id: 'n-debt', kind: NotificationKind.debtReminder, tripId: 't-roma', tripName: 'Roma in primavera', actorName: '',
          subject: subject, amountCents: cents, currency: 'EUR', count: count, createdAt: DateTime(2027, 4, 13, 10), read: false,
        );
    expect(notificationText(debt(-3000, 1, 'Marco Rossi')), 'Conti ancora aperti: devi 30,00 € a Marco Rossi');
    expect(notificationText(debt(6000, 2, null)), 'Conti ancora aperti: 2 persone ti devono 60,00 €');
    expect(notificationRoute(debt(6000, 2, null)), '/trips/t-roma?section=budget');
  });

  testWidgets('segna tutte come lette', (tester) async {
    final notifications = FakeNotificationsRepository(sample: true);
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), notifications: notifications);
    await tester.tap(find.text('Notifiche'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mark-all-read')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unread-dot')), findsNothing);
    expect(find.byKey(const Key('mark-all-read')), findsNothing);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('il server segnala nuove notifiche e il numero si aggiorna subito', (tester) async {
    final notifications = FakeNotificationsRepository();
    final realtime = FakeTripRealtime();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), notifications: notifications, realtime: realtime);
    expect(find.byType(Badge), findsNothing);

    notifications.items.add(AppNotification(
      id: 'n-9', kind: NotificationKind.tripDeleted, tripId: null, tripName: 'Lisbona', actorName: 'Anna Verdi',
      count: 1, createdAt: notificationsNow, read: false,
    ));
    realtime.emitNotificationsChanged();
    await tester.pumpAndSettle();
    expect(badge('1'), findsOneWidget);

    await tester.tap(find.text('Notifiche'));
    await tester.pumpAndSettle();
    expect(find.text('Anna Verdi ha eliminato il viaggio'), findsOneWidget);
    // Il viaggio non c'è più: la notifica si segna come letta ma non apre nulla.
    await tester.tap(find.text('Anna Verdi ha eliminato il viaggio'));
    await tester.pumpAndSettle();
    expect(find.text('Notifiche'), findsWidgets);
    expect(find.byKey(const Key('unread-dot')), findsNothing);
  });
}
