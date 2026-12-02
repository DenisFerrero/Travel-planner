import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/live_service.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'device_notifications_test.dart' show FakeBackgroundSession, FakeLiveService, FakeLocalNotifications, FakeScheduler;
import 'helpers.dart';

TripSummary _trip(String id, DateTime start, DateTime end) =>
    TripSummary(id: id, name: id, startDate: start, endDate: end, role: TripRole.owner, memberCount: 3, stopCount: 5);

AppNotification _notification(String id, DateTime at) => AppNotification(
  id: id,
  kind: NotificationKind.expenseAdded,
  tripId: 't-roma',
  tripName: 'Roma in primavera',
  actorName: 'Marco Rossi',
  subject: 'Cena a Trastevere',
  amountCents: 8640,
  currency: 'EUR',
  count: 1,
  createdAt: at,
  read: false,
);

void main() {
  final roma = _trip('t-roma', DateTime(2027, 4, 10), DateTime(2027, 4, 12));

  test('finestra del viaggio: dal giorno prima della partenza a fine dell’ultimo giorno', () {
    expect(liveUntilOf([roma], DateTime(2027, 4, 8, 23, 59)), isNull);
    expect(liveUntilOf([roma], DateTime(2027, 4, 9)), DateTime(2027, 4, 13));
    expect(liveUntilOf([roma], DateTime(2027, 4, 12, 23, 59)), DateTime(2027, 4, 13));
    expect(liveUntilOf([roma], DateTime(2027, 4, 13)), isNull);
    // Due viaggi che si toccano: vale quello che finisce più tardi.
    final napoli = _trip('t-napoli', DateTime(2027, 4, 13), DateTime(2027, 4, 15));
    expect(liveUntilOf([roma, napoli], DateTime(2027, 4, 12, 20)), DateTime(2027, 4, 16));
  });

  test('scelte salvate e rilette', () {
    final state = DeviceNotificationsState(groupEnabled: true, liveEnabled: true, liveUntil: DateTime(2027, 4, 13), liveAt: DateTime(2027, 4, 11, 9));
    final read = DeviceNotificationsState.fromJson(state.toJson());
    expect((read.liveEnabled, read.liveUntil, read.liveAt), (true, DateTime(2027, 4, 13), DateTime(2027, 4, 11, 9)));
    expect(read.liveNow(DateTime(2027, 4, 12)), isTrue);
    expect(read.liveNow(DateTime(2027, 4, 13)), isFalse);
    // Senza le notifiche del gruppo la scelta non vale.
    expect(read.copyWith(groupEnabled: false).liveNow(DateTime(2027, 4, 12)), isFalse);
    expect(read.copyWith(liveUntil: () => null).liveUntil, isNull);
  });

  group('servizio in viaggio', () {
    late MemoryDeviceNotificationsStore store;
    late FakeBackgroundSession session;
    late FakeLocalNotifications local;
    late DateTime now;
    var refreshes = 0;
    ApiException? refreshError;
    var notifications = <AppNotification>[];
    var trips = <TripSummary>[];

    LiveWatcher watcher() => LiveWatcher(
      store: store,
      session: session,
      notifications: local,
      refresh: (token) async {
        refreshes++;
        if (refreshError case final e?) throw e;
        return (accessToken: 'access-$refreshes', refreshToken: 'live-$refreshes');
      },
      fetchNotifications: (_) async => notifications,
      fetchTrips: (_) async => trips,
      clock: () => now,
    );

    setUp(() {
      now = DateTime(2027, 4, 11, 10);
      store = MemoryDeviceNotificationsStore(
        DeviceNotificationsState(groupEnabled: true, liveEnabled: true, liveUntil: DateTime(2027, 4, 13), lastSeen: DateTime(2027, 4, 11, 9)),
      );
      session = FakeBackgroundSession()..token = 'live-0';
      local = FakeLocalNotifications();
      refreshes = 0;
      refreshError = null;
      notifications = [];
      trips = [roma];
    });

    test('una notifica segnalata dal server compare subito', () async {
      final w = watcher();
      notifications = [_notification('n-1', DateTime(2027, 4, 11, 9, 58))];
      expect(await w.check(), isTrue);
      expect(local.shown.values.single.title, 'Roma in primavera');
      expect(store.state.liveAt, now);
      // Il token d'accesso si riusa finché non sta per scadere; la sessione ruota.
      await w.check();
      expect((refreshes, session.token), (1, 'live-1'));
      now = now.add(const Duration(minutes: 11));
      await w.check();
      expect((refreshes, session.token), (2, 'live-2'));
    });

    test('con l’app viva le notifiche le mostra lei', () async {
      store.state = store.state.copyWith(aliveAt: now.subtract(const Duration(minutes: 1)));
      notifications = [_notification('n-1', DateTime(2027, 4, 11, 9, 58))];
      expect(await watcher().check(), isTrue);
      expect(local.shown, isEmpty);
    });

    test('a fine viaggio si spegne, a meno che ne cominci un altro', () async {
      now = DateTime(2027, 4, 13, 0, 5);
      trips = [roma, _trip('t-napoli', DateTime(2027, 4, 14), DateTime(2027, 4, 15))];
      expect(await watcher().check(), isTrue);
      expect(store.state.liveUntil, DateTime(2027, 4, 16));

      now = DateTime(2027, 4, 16, 0, 5);
      expect(await watcher().check(), isFalse);
      expect(store.state.liveUntil, isNull);
    });

    test('scelta spenta o sessione revocata: si spegne', () async {
      store.state = store.state.copyWith(liveEnabled: false);
      expect(await watcher().check(), isFalse);
      expect(refreshes, 0);

      store.state = store.state.copyWith(liveEnabled: true);
      refreshError = ApiException('Sessione non valida', statusCode: 401);
      expect(await watcher().check(), isFalse);
      expect(session.token, isNull);
    });

    test('senza rete resta acceso finché dura il viaggio', () async {
      refreshError = ApiException('Server non raggiungibile');
      expect(await watcher().check(), isTrue);
      now = DateTime(2027, 4, 13, 1);
      expect(await watcher().check(), isFalse);
    });

    test('spento, il controllo periodico torna a mostrare le notifiche', () async {
      store.state = store.state.copyWith(liveAt: () => now);
      await watcher().stopped();
      expect(store.state.liveAt, isNull);
    });
  });

  group('scelta nell’account', () {
    late MemoryDeviceNotificationsStore store;
    late FakeBackgroundSession liveSession;
    late FakeLiveService live;
    late List<Override> overrides;
    // Il giorno prima della partenza del viaggio di prova (10–12 aprile 2027).
    var clock = DateTime(2027, 4, 9, 18);

    setUp(() {
      clock = DateTime(2027, 4, 9, 18);
      store = MemoryDeviceNotificationsStore(const DeviceNotificationsState(groupEnabled: true));
      liveSession = FakeBackgroundSession();
      live = FakeLiveService(battery: false);
      overrides = [
        deviceNotificationsSupportedProvider.overrideWithValue(true),
        localNotificationsProvider.overrideWithValue(FakeLocalNotifications()),
        deviceNotificationsStoreProvider.overrideWithValue(store),
        backgroundSchedulerProvider.overrideWithValue(FakeScheduler()),
        backgroundSessionProvider.overrideWithValue(FakeBackgroundSession()..token = 'refresh-background'),
        backgroundSessionIssuerProvider.overrideWithValue(() async => 'refresh-background'),
        backgroundSessionRevokerProvider.overrideWithValue((_) async {}),
        liveServiceProvider.overrideWithValue(live),
        liveSessionProvider.overrideWithValue(liveSession),
        liveSessionIssuerProvider.overrideWithValue(() async => 'refresh-live'),
        tripClockProvider.overrideWithValue(() => clock),
      ];
    });

    Future<void> openAccount(WidgetTester tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('device-live')));
      await tester.pumpAndSettle();
    }

    testWidgets('accesa: batteria senza limitazioni, sessione propria e servizio acceso durante il viaggio', (tester) async {
      await openAccount(tester);
      expect(find.byKey(const Key('device-battery')), findsNothing);

      await tester.tap(find.byKey(const Key('device-live')));
      await tester.pumpAndSettle();
      expect(store.state.liveEnabled, isTrue);
      expect(live.batteryRequests, 1);
      expect(liveSession.token, 'refresh-live');
      expect(store.state.liveUntil, DateTime(2027, 4, 13));
      expect(live.isRunning, isTrue);

      // Spenta: servizio fermo e sessione chiusa.
      await tester.tap(find.byKey(const Key('device-live')));
      await tester.pumpAndSettle();
      expect(live.isRunning, isFalse);
      expect(liveSession.token, isNull);
    });

    testWidgets('batteria con limitazioni: l’avviso porta alle impostazioni', (tester) async {
      store.state = const DeviceNotificationsState(groupEnabled: true, liveEnabled: true);
      await openAccount(tester);
      await tester.ensureVisible(find.byKey(const Key('device-battery')));
      await tester.tap(find.byKey(const Key('device-battery')));
      await tester.pumpAndSettle();
      expect(live.batteryRequests, 1);
      expect(find.byKey(const Key('device-battery')), findsNothing);
    });

    testWidgets('fuori dal viaggio il servizio resta spento; senza notifiche del gruppo la scelta non c’è', (tester) async {
      clock = DateTime(2027, 5, 1);
      store.state = const DeviceNotificationsState(groupEnabled: true, liveEnabled: true);
      live.isRunning = true;
      await openAccount(tester);
      expect(live.isRunning, isFalse);
      expect(store.state.liveUntil, isNull);

      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('device-live')), findsNothing);
    });

    testWidgets('uscendo dall’account il servizio si spegne', (tester) async {
      store.state = const DeviceNotificationsState(groupEnabled: true, liveEnabled: true);
      liveSession.token = 'refresh-live';
      await openAccount(tester);
      expect(live.isRunning, isTrue);
      await tester.ensureVisible(find.text('Esci'));
      await tester.tap(find.text('Esci'));
      await tester.pumpAndSettle();
      expect(live.isRunning, isFalse);
      expect(liveSession.token, isNull);
      expect(store.state.liveEnabled, isFalse);
    });
  });
}
