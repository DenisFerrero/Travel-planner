import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/application/notification_texts.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/notifications/device/background_check.dart';
import 'package:travel_planner/features/notifications/device/device_notifier.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/live_service.dart';
import 'package:travel_planner/features/notifications/device/local_notifications.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'fakes_trips.dart';
import 'helpers.dart';

/// Notifiche di Android finte: registra cosa l'app mostra e programma.
class FakeLocalNotifications implements LocalNotifications {
  FakeLocalNotifications({this.allowed = true, this.exact = true});

  bool allowed;
  bool exact;
  var permissionRequests = 0;
  var exactRequests = 0;
  final shown = <int, ({String title, String body, String route, String? group})>{};
  final summaries = <String>[];
  final scheduled = <int, ({tz.TZDateTime at, String title, String body, bool exact})>{};
  final cancelled = <int>[];

  @override
  Future<void> init({void Function(String route)? onTap}) async {}

  @override
  Future<String?> launchRoute() async => null;

  @override
  Future<void> show({required int id, required NotificationChannel channel, required String title, required String body, required String route, String? group}) async =>
      shown[id] = (title: title, body: body, route: route, group: group);

  @override
  Future<void> showGroupSummary({required int id, required String group, required String title}) async => summaries.add(group);

  @override
  Future<void> schedule({required int id, required tz.TZDateTime at, required String title, required String body, required String route, required bool exact}) async =>
      scheduled[id] = (at: at, title: title, body: body, exact: exact);

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    shown.remove(id);
    scheduled.remove(id);
  }

  @override
  Future<bool> notificationsAllowed() async => allowed;

  @override
  Future<bool> requestNotifications() async {
    permissionRequests++;
    return allowed = true;
  }

  @override
  Future<bool> exactAlarmsAllowed() async => exact;

  @override
  Future<void> requestExactAlarms() async => exactRequests++;
}

/// Servizio in primo piano finto: registra accensioni e spegnimenti.
class FakeLiveService implements LiveService {
  FakeLiveService({this.battery = true, this.allowStart = true});

  bool battery;
  bool allowStart;
  var isRunning = false;
  var starts = 0;
  var batteryRequests = 0;

  @override
  Future<bool> running() async => isRunning;

  @override
  Future<bool> start() async {
    starts++;
    return isRunning = allowStart;
  }

  @override
  Future<void> stop() async => isRunning = false;

  @override
  Future<bool> batteryUnrestricted() async => battery;

  @override
  Future<void> requestBatteryUnrestricted() async {
    batteryRequests++;
    battery = true;
  }
}

class FakeScheduler implements BackgroundScheduler {
  var registered = false;

  @override
  Future<void> register() async => registered = true;

  @override
  Future<void> cancel() async => registered = false;
}

class FakeBackgroundSession implements BackgroundSession {
  String? token;
  var reads = 0;

  @override
  Future<String?> read() async {
    reads++;
    return token;
  }

  @override
  Future<void> write(String? refreshToken) async => token = refreshToken;
}

AppNotification _notification(String id, DateTime at, {bool read = false, NotificationKind kind = NotificationKind.expenseAdded}) => AppNotification(
  id: id,
  kind: kind,
  tripId: 't-roma',
  tripName: 'Roma in primavera',
  actorName: 'Marco Rossi',
  subject: 'Cena a Trastevere',
  amountCents: 8640,
  currency: 'EUR',
  count: 1,
  createdAt: at,
  read: read,
);

/// Lo stesso viaggio in un altro fuso orario.
Trip _inZone(Trip trip, String timeZone) => Trip(
  id: trip.id,
  name: trip.name,
  startDate: trip.startDate,
  endDate: trip.endDate,
  timeZone: timeZone,
  currency: trip.currency,
  role: trip.role,
  version: trip.version,
  members: trip.members,
  days: trip.days,
);

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('promemoria', () {
    test('partenza della giornata e tappe a orario fisso, nel fuso del viaggio', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      final day = trip.days.first;
      final lunch = day.stops.firstWhere((s) => s.fixedTime == '13:00');
      // La sera prima della partenza, ora italiana.
      final now = DateTime.utc(2027, 4, 9, 18);

      final reminders = computeReminders([trip], now: now, leadMinutes: 30);

      final start = reminders.firstWhere((r) => r.id == notificationIdOf('reminder:day:${day.id}'));
      expect(start.at.toUtc(), DateTime.utc(2027, 4, 10, 6, 30)); // 08:30 a Roma (ora legale)
      expect(start.title, 'Tra 30 min si parte');
      expect(start.body, 'Roma antica: partenza alle 09:00 da Hotel Monti');
      expect(start.payload, '/trips/t-roma');

      final stop = reminders.firstWhere((r) => r.id == notificationIdOf('reminder:stop:${lunch.id}'));
      final leaveMinute = 13 * 60 - lunch.leg!.durationMinutes - 30;
      expect(stop.at.toUtc(), DateTime.utc(2027, 4, 10, 11).add(Duration(minutes: leaveMinute - 13 * 60)));
      expect(stop.title, 'Tra 30 min si parte per ${lunch.name}');
      expect(stop.body, startsWith('Arrivo alle 13:00, '));

      // Le tappe senza orario fisso non hanno promemoria; tutti in ordine di tempo.
      expect(reminders.map((r) => r.at), orderedEquals([...reminders.map((r) => r.at)]..sort()));
      expect(reminders.where((r) => r.id == notificationIdOf('reminder:stop:${day.stops.first.id}')), isEmpty);

      // A Lisbona (un'ora indietro) la stessa ora locale cade un'ora dopo.
      final lisbon = computeReminders([_inZone(trip, 'Europe/Lisbon')], now: now, leadMinutes: 30);
      expect(lisbon.first.at.toUtc(), DateTime.utc(2027, 4, 10, 7, 30));
    });

    test('solo nel futuro vicino, con un massimo', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      // A metà del primo giorno: la partenza è passata.
      final midday = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 10), leadMinutes: 15);
      expect(midday.any((r) => r.id == notificationIdOf('reminder:day:${trip.days.first.id}')), isFalse);
      expect(midday, isNotEmpty);
      // Un mese prima: niente, è oltre i 7 giorni.
      expect(computeReminders([trip], now: DateTime.utc(2027, 3, 1), leadMinutes: 15), isEmpty);
      expect(computeReminders([trip], now: DateTime.utc(2027, 4, 9), leadMinutes: 15, max: 2), hasLength(2));
    });

    test('in spagnolo', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      applyLocale(const Locale('es'));
      addTearDown(() => applyLocale(const Locale('it')));
      final reminders = computeReminders([trip], now: DateTime.utc(2027, 4, 9, 18), leadMinutes: 60);
      expect(reminders.first.title, 'Salida en 60 min');
      expect(reminders.first.body, 'Roma antica: salida a las 09:00 desde Hotel Monti');
    });

    test('riprogrammare toglie quelli che non servono più', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      final local = FakeLocalNotifications(exact: false);
      final store = MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true, reminderIds: [42]));
      final notifier = DeviceNotifier(notifications: local, store: store, clock: () => DateTime.utc(2027, 4, 9, 18));

      final count = await notifier.syncReminders([trip]);
      expect(count, greaterThan(1));
      expect(local.cancelled, [42]);
      expect(local.scheduled, hasLength(count));
      // Senza il permesso per gli allarmi esatti si programmano comunque, con tolleranza.
      expect(local.scheduled.values.every((s) => !s.exact), isTrue);
      expect(store.state.reminderIds.toSet(), local.scheduled.keys.toSet());

      // Spenti i promemoria, si tolgono tutti.
      store.state = store.state.copyWith(remindersEnabled: false);
      await notifier.syncReminders([trip]);
      expect(local.scheduled, isEmpty);
      expect(store.state.reminderIds, isEmpty);
    });
  });

  group('notifiche del gruppo', () {
    test('si mostrano una volta sola, raggruppate per viaggio', () async {
      final local = FakeLocalNotifications();
      final seen = DateTime(2027, 4, 2, 18);
      final store = MemoryDeviceNotificationsStore(DeviceNotificationsState(groupEnabled: true, lastSeen: seen));
      final notifier = DeviceNotifier(notifications: local, store: store);
      final items = [
        _notification('n-new', seen.add(const Duration(minutes: 5))),
        _notification('n-read', seen.add(const Duration(minutes: 6)), read: true),
        _notification('n-old', seen.subtract(const Duration(minutes: 5))),
      ];

      expect(await notifier.showNew(items), 1);
      final shown = local.shown[notificationIdOf('group:n-new')]!;
      expect(shown.title, 'Roma in primavera');
      expect(shown.body, 'Marco Rossi ha aggiunto la spesa “Cena a Trastevere” (86,40 €)');
      expect(shown.route, '/trips/t-roma?section=budget');
      expect(shown.group, 'trip:t-roma');
      expect(local.summaries, ['trip:t-roma']);
      expect(store.state.lastSeen, seen.add(const Duration(minutes: 6)));

      // Il giro successivo (app o controllo in background) non le ripete.
      local.shown.clear();
      expect(await notifier.showNew(items), 0);
      expect(local.shown, isEmpty);

      // Con l'app aperta davanti agli occhi si segnano solo come viste.
      final later = _notification('n-later', seen.add(const Duration(minutes: 9)));
      expect(await notifier.showNew([later, ...items], visible: true), 0);
      expect(store.state.lastSeen, later.createdAt);

      // Aprendo l'app si tolgono dal telefono quelle mostrate.
      await notifier.clearShown();
      expect(local.cancelled, containsAll([notificationIdOf('group:n-new'), notificationIdOf('summary:trip:t-roma')]));
      expect(store.state.shownGroupIds, isEmpty);
    });

    test('spente, non si mostra nulla', () async {
      final local = FakeLocalNotifications();
      final notifier = DeviceNotifier(notifications: local, store: MemoryDeviceNotificationsStore());
      expect(await notifier.showNew([_notification('n-1', DateTime(2027, 4, 2))]), 0);
      expect(local.shown, isEmpty);
    });

    test('ogni notifica porta alla sezione giusta', () {
      AppNotification of(NotificationKind kind) => _notification('n', DateTime(2027), kind: kind);
      expect(notificationRoute(of(NotificationKind.checklistAssigned)), '/trips/t-roma?section=lists');
      expect(notificationRoute(of(NotificationKind.budgetExceeded)), '/trips/t-roma?section=budget');
      expect(notificationRoute(of(NotificationKind.proposalAdded)), '/trips/t-roma?section=proposals');
      expect(notificationRoute(of(NotificationKind.diaryAdded)), '/trips/t-roma?section=plan');
      expect(notificationRoute(of(NotificationKind.expenseAdded)), '/trips/t-roma?section=budget');
      expect(notificationRoute(of(NotificationKind.attachmentAdded)), '/trips/t-roma?section=documents');
      // Anche durante il viaggio le modifiche al programma aprono il programma, non "Oggi".
      expect(notificationRoute(of(NotificationKind.tripChanged)), '/trips/t-roma?section=plan');
      expect(notificationRoute(of(NotificationKind.memberRemoved)), '/notifications');
    });

    test('il controllo in background lascia fare all’app se è viva', () async {
      final session = FakeBackgroundSession();
      final now = DateTime(2027, 4, 2, 18);
      // App viva da un minuto: nessuna chiamata, nemmeno il token.
      await runBackgroundCheck(
        store: MemoryDeviceNotificationsStore(DeviceNotificationsState(groupEnabled: true, aliveAt: now.subtract(const Duration(minutes: 1)))),
        session: session,
        notifications: FakeLocalNotifications(),
        clock: () => now,
      );
      expect(session.reads, 0);
      // Tutto spento: idem.
      await runBackgroundCheck(store: MemoryDeviceNotificationsStore(), session: session, notifications: FakeLocalNotifications(), clock: () => now);
      expect(session.reads, 0);
      // App chiusa da tempo ma senza sessione: si ferma dopo averla cercata.
      await runBackgroundCheck(
        store: MemoryDeviceNotificationsStore(DeviceNotificationsState(groupEnabled: true, aliveAt: now.subtract(const Duration(hours: 1)))),
        session: session,
        notifications: FakeLocalNotifications(),
        clock: () => now,
      );
      expect(session.reads, 1);
    });
  });

  group('impostazioni nell’account', () {
    late FakeLocalNotifications local;
    late MemoryDeviceNotificationsStore store;
    late FakeScheduler scheduler;
    late FakeBackgroundSession session;
    late List<Override> overrides;

    setUp(() {
      local = FakeLocalNotifications(allowed: false, exact: false);
      store = MemoryDeviceNotificationsStore();
      scheduler = FakeScheduler();
      session = FakeBackgroundSession();
      overrides = [
        deviceNotificationsSupportedProvider.overrideWithValue(true),
        localNotificationsProvider.overrideWithValue(local),
        deviceNotificationsStoreProvider.overrideWithValue(store),
        backgroundSchedulerProvider.overrideWithValue(scheduler),
        backgroundSessionProvider.overrideWithValue(session),
        backgroundSessionIssuerProvider.overrideWithValue(() async => 'refresh-background'),
        backgroundSessionRevokerProvider.overrideWithValue((_) async {}),
        liveServiceProvider.overrideWithValue(FakeLiveService()),
      ];
    });

    testWidgets('accendere le notifiche chiede il permesso e avvia il controllo in background', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Notifiche sul telefono'), findsOneWidget);
      expect(store.state.language, 'it');

      // Sul telefono la sezione è sotto il calendario in abbonamento: si scorre.
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(store.state.groupEnabled, isTrue);
      expect(store.state.lastSeen, isNotNull);
      expect(local.permissionRequests, 1);
      expect(scheduler.registered, isTrue);
      expect(session.token, 'refresh-background');

      // Promemoria: anticipo a scelta e avviso sugli orari precisi.
      await tester.ensureVisible(find.byKey(const Key('device-reminders')));
      await tester.tap(find.byKey(const Key('device-reminders')));
      await tester.pumpAndSettle();
      expect(store.state.remindersEnabled, isTrue);
      await tester.ensureVisible(find.text('60 min'));
      await tester.tap(find.text('60 min'));
      await tester.pumpAndSettle();
      expect(store.state.leadMinutes, 60);
      await tester.ensureVisible(find.byKey(const Key('device-exact')));
      await tester.tap(find.byKey(const Key('device-exact')));
      await tester.pumpAndSettle();
      expect(local.exactRequests, 1);

      // Tutto spento: niente controllo in background né sessione.
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('device-reminders')));
      await tester.tap(find.byKey(const Key('device-reminders')));
      await tester.pumpAndSettle();
      expect(scheduler.registered, isFalse);
      expect(session.token, isNull);
    });

    testWidgets('uscendo dall’account si spegne tutto', (tester) async {
      store.state = const DeviceNotificationsState(groupEnabled: true, remindersEnabled: true, reminderIds: [7]);
      session.token = 'refresh-background';
      scheduler.registered = true;
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Esci'));
      await tester.tap(find.text('Esci'));
      await tester.pumpAndSettle();

      expect(store.state.anyEnabled, isFalse);
      expect(local.cancelled, contains(7));
      expect(scheduler.registered, isFalse);
      expect(session.token, isNull);
    });

    testWidgets('nel browser la sezione non c’è', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Notifiche sul telefono'), findsNothing);
    });
  });
}
