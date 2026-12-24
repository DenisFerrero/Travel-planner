import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/core/server/server_store.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/application/notification_texts.dart';
import 'package:travel_planner/features/notifications/application/push_notifications.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/notifications/device/background_check.dart';
import 'package:travel_planner/features/notifications/device/device_notifier.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/local_notifications.dart';
import 'package:travel_planner/features/notifications/device/push.dart';
import 'package:travel_planner/features/notifications/device/push_io.dart' show AndroidPushDevice;
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/notifications/presentation/notifications_screen.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:pointycastle/export.dart';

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
  Future<void> show({
    required int id,
    required NotificationChannel channel,
    required String title,
    required String body,
    required String route,
    String? group,
  }) async => shown[id] = (title: title, body: body, route: route, group: group);

  @override
  Future<void> showGroupSummary({required int id, required String group, required String title}) async => summaries.add(group);

  @override
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required String title,
    required String body,
    required String route,
    required bool exact,
  }) async => scheduled[id] = (at: at, title: title, body: body, exact: exact);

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

/// Telefono o browser finto per le notifiche push: registra iscrizioni e disiscrizioni.
/// Come il telefono vero: programmare un promemoria è una chiamata che dura.
class _SlowNotifications extends FakeLocalNotifications {
  final first = Completer<void>();
  final go = Completer<void>();

  @override
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required String title,
    required String body,
    required String route,
    required bool exact,
  }) async {
    if (!first.isCompleted) first.complete();
    await go.future;
    await super.schedule(id: id, at: at, title: title, body: body, route: route, exact: exact);
  }
}

class FakePushDevice implements PushDevice {
  FakePushDevice({this.kind = 'Fcm', this.allow = true});

  final String kind;
  bool allow;
  var subscriptions = 0;
  var token = 0;
  PushRegistration? registration;
  final receivedController = StreamController<PushMessage>.broadcast();
  final openedController = StreamController<String>.broadcast();
  final changedController = StreamController<void>.broadcast();

  @override
  bool get available => true;

  @override
  bool supported(PushConfig config) => kind == 'Fcm' ? config.android != null : config.webKey != null;

  @override
  Future<PushRegistration?> subscribe(PushConfig config, String language) async {
    subscriptions++;
    if (!allow) return null;
    return registration ??= PushRegistration(
      kind: kind,
      address: 'device-${++token}',
      key: kind == 'Fcm' ? 'phone-key' : 'p256dh',
      auth: kind == 'Fcm' ? null : 'browser-auth',
    );
  }

  @override
  Future<PushRegistration?> current() async => registration;

  @override
  Future<void> unsubscribe() async => registration = null;

  @override
  Stream<PushMessage> get received => receivedController.stream;

  @override
  Stream<String> get opened => openedController.stream;

  @override
  Stream<void> get changed => changedController.stream;
}

/// API delle notifiche push finta: Firebase configurato o no, registrazioni e rimozioni ricevute.
class FakePushApi implements PushApi {
  FakePushApi({this.android = true});

  bool android;
  final registered = <Map<String, dynamic>>[];
  final removed = <Map<String, dynamic>>[];

  @override
  Future<PushConfig> config() async =>
      PushConfig(android: android ? const {'apiKey': 'k', 'appId': 'a', 'senderId': 's', 'projectId': 'p'} : null, webKey: 'web-key');

  @override
  Future<void> register(Map<String, dynamic> body) async => registered.add(body);

  @override
  Future<void> remove(Map<String, dynamic> body) async => removed.add(body);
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

AppNotification _notification(String id, DateTime at, {bool read = false, NotificationKind kind = NotificationKind.expenseAdded}) =>
    AppNotification(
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

/// Lo stesso viaggio in un altro fuso orario (anche le giornate).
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
  days: [for (final d in trip.days) d.copyWith(timeZone: timeZone)],
);

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('promemoria', () {
    test('partenza della giornata e tappe a orario fisso, nel fuso della giornata', () async {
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
      final store = MemoryDeviceNotificationsStore(DeviceNotificationsState(remindersEnabled: true, reminders: {42: DateTime.utc(2027, 4, 10, 7)}));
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

    test('spegnere i promemoria durante un ricalcolo: restano spenti e senza notifiche', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      final local = _SlowNotifications();
      final store = MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true));
      final notifier = DeviceNotifier(notifications: local, store: store, clock: () => DateTime.utc(2027, 4, 9, 18));

      final running = notifier.syncReminders([trip]);
      await local.first.future;
      await store.update((s) => s.copyWith(remindersEnabled: false));
      await notifier.syncReminders(const []);
      local.go.complete();

      expect(await running, 0);
      expect(store.state.remindersEnabled, isFalse);
      expect(store.state.reminderIds, isEmpty);
      expect(local.scheduled, isEmpty);
    });

    test('app e ricezione push scrivono insieme lo stesso file: non si perde niente', () async {
      final dir = await Directory.systemTemp.createTemp('device_state_test');
      addTearDown(() => dir.delete(recursive: true));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
      final app = FileDeviceNotificationsStore(), push = FileDeviceNotificationsStore();
      await Future.wait([
        for (var i = 0; i < 20; i++) (i.isEven ? app : push).update((s) => s.copyWith(shownGroupIds: [...s.shownGroupIds, i])),
      ]);
      expect((await app.load()).shownGroupIds, unorderedEquals([for (var i = 0; i < 20; i++) i]));
    });

    test('uscendo senza rete il telefono dimentica subito la chiave delle push', () async {
      FlutterSecureStorage.setMockInitialValues({
        'push_token': 'token-fcm',
        'push_key': base64.encode(Uint8List(32)),
        'push_firebase': jsonEncode({'apiKey': 'a', 'appId': 'b', 'senderId': 'c', 'projectId': 'd'}),
      });
      final device = AndroidPushDevice();
      expect(await device.current(), isNotNull);
      // Firebase non risponde, come senza rete: i messaggi che arrivano ancora non si possono più aprire.
      await expectLater(device.unsubscribe(), throwsA(anything));
      expect(await const FlutterSecureStorage().read(key: 'push_key'), isNull);
    });

    test('riprogrammare non toglie quelli già scattati o in arrivo', () async {
      final trip = await FakeTripsRepository(withHotel: true).get('t-roma');
      final local = FakeLocalNotifications(exact: false);
      final store = MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true));
      var now = DateTime.utc(2027, 4, 9, 18);
      final notifier = DeviceNotifier(notifications: local, store: store, clock: () => now);
      await notifier.syncReminders([trip]);
      final first = store.state.reminders.entries.reduce((a, b) => a.value.isBefore(b.value) ? a : b);

      // Cinque minuti dopo la sua ora (sulla tendina, o non ancora consegnato senza allarmi esatti): resta.
      now = first.value.add(const Duration(minutes: 5));
      await notifier.syncReminders([trip]);
      expect(local.cancelled, isNot(contains(first.key)));
      expect(store.state.reminders.containsKey(first.key), isFalse);
      // Uno futuro che non serve più (promemoria spenti) si toglie.
      final future = store.state.reminderIds.first;
      store.state = store.state.copyWith(remindersEnabled: false);
      await notifier.syncReminders([trip]);
      expect(local.cancelled, contains(future));
      expect(local.cancelled, isNot(contains(first.key)));
    });
  });

  group('notifiche del gruppo', () {
    test('arrivano cifrate per il telefono e si mostrano raggruppate per viaggio', () async {
      final key = Uint8List.fromList(List.generate(32, (i) => i));
      final message = openPhoneMessage(
        _seal(key, {
          'id': 'n-1',
          'trip': 't-roma',
          'title': 'Roma in primavera',
          'body': 'Marco Rossi ha aggiunto la spesa “Cena a Trastevere” (86,40 €)',
          'route': '/trips/t-roma?section=budget',
        }),
        key,
      );
      expect(message.title, 'Roma in primavera');
      // Con un'altra chiave non si apre.
      expect(() => openPhoneMessage(_seal(Uint8List(32), {'id': 'n-1'}), key), throwsA(anything));

      final local = FakeLocalNotifications();
      final store = MemoryDeviceNotificationsStore();
      final notifier = DeviceNotifier(notifications: local, store: store);
      await notifier.showPushed(message);
      final shown = local.shown[notificationIdOf('group:n-1')]!;
      expect(shown.body, 'Marco Rossi ha aggiunto la spesa “Cena a Trastevere” (86,40 €)');
      expect(shown.route, '/trips/t-roma?section=budget');
      expect(shown.group, 'trip:t-roma');
      expect(local.summaries, ['trip:t-roma']);

      // La stessa notifica cresciuta ("ha fatto 3 modifiche") sostituisce quella sul telefono.
      await notifier.showPushed(PushMessage(id: 'n-1', tripId: 't-roma', title: 'Roma in primavera', body: 'altro', route: '/'));
      expect(local.shown[notificationIdOf('group:n-1')]!.body, 'altro');
      expect(store.state.shownGroupIds, [notificationIdOf('group:n-1'), notificationIdOf('summary:trip:t-roma')]);

      // Aprendo l'app si tolgono dal telefono quelle mostrate.
      await notifier.clearShown();
      expect(local.cancelled, containsAll([notificationIdOf('group:n-1'), notificationIdOf('summary:trip:t-roma')]));
      expect(store.state.shownGroupIds, isEmpty);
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
        store: MemoryDeviceNotificationsStore(
          DeviceNotificationsState(remindersEnabled: true, aliveAt: now.subtract(const Duration(minutes: 1))),
        ),
        server: MemoryServerStore(const SavedServer(address: 'https://viaggi.example.com')),
        session: session,
        notifications: FakeLocalNotifications(),
        clock: () => now,
      );
      expect(session.reads, 0);
      // Tutto spento: idem.
      await runBackgroundCheck(
        store: MemoryDeviceNotificationsStore(),
        server: MemoryServerStore(const SavedServer(address: 'https://viaggi.example.com')),
        session: session,
        notifications: FakeLocalNotifications(),
        clock: () => now,
      );
      expect(session.reads, 0);
      // App chiusa da tempo ma senza sessione: si ferma dopo averla cercata.
      await runBackgroundCheck(
        store: MemoryDeviceNotificationsStore(
          DeviceNotificationsState(remindersEnabled: true, aliveAt: now.subtract(const Duration(hours: 1))),
        ),
        server: MemoryServerStore(const SavedServer(address: 'https://viaggi.example.com')),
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
    late FakePushDevice device;
    late FakePushApi api;
    late List<Override> overrides;

    setUp(() {
      local = FakeLocalNotifications(allowed: false, exact: false);
      store = MemoryDeviceNotificationsStore();
      scheduler = FakeScheduler();
      session = FakeBackgroundSession();
      device = FakePushDevice();
      api = FakePushApi();
      overrides = [
        deviceNotificationsSupportedProvider.overrideWithValue(true),
        localNotificationsProvider.overrideWithValue(local),
        deviceNotificationsStoreProvider.overrideWithValue(store),
        backgroundSchedulerProvider.overrideWithValue(scheduler),
        backgroundSessionProvider.overrideWithValue(session),
        backgroundSessionIssuerProvider.overrideWithValue(() async => 'refresh-background'),
        backgroundSessionRevokerProvider.overrideWithValue((_) async {}),
        pushDeviceProvider.overrideWithValue(device),
        pushApiProvider.overrideWithValue(api),
      ];
    });

    testWidgets('notifiche del gruppo per push, promemoria con il controllo in background', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Notifiche sul telefono'), findsOneWidget);
      expect(store.state.language, 'it');
      // Spente finché l'utente non le accende.
      expect(device.subscriptions, 0);

      // Sul telefono la sezione è sotto il calendario in abbonamento: si scorre.
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(api.registered, [
        {'kind': 'Fcm', 'address': 'device-1', 'key': 'phone-key', 'auth': null, 'language': 'it'},
      ]);
      // Le notifiche del gruppo non hanno bisogno del controllo in background.
      expect(scheduler.registered, isFalse);
      expect(session.token, isNull);

      // Nuovo token di Firebase: si registra di nuovo.
      device.registration = null;
      device.changedController.add(null);
      await tester.pumpAndSettle();
      expect(api.registered.last['address'], 'device-2');

      // Con l'app in background la notifica arrivata all'app si mostra sul telefono; davanti agli occhi no.
      const message = PushMessage(id: 'n-1', tripId: 't-roma', title: 'Roma in primavera', body: 'Ciao', route: '/trips/t-roma');
      device.receivedController.add(message);
      await tester.pumpAndSettle();
      expect(local.shown, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      device.receivedController.add(message);
      await tester.pumpAndSettle();
      expect(local.shown[notificationIdOf('group:n-1')]?.body, 'Ciao');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      // Stessa lingua e stesso account: niente registrazione in più.
      expect(api.registered, hasLength(2));

      // Promemoria: permesso, controllo in background, anticipo a scelta e avviso sugli orari precisi.
      await tester.ensureVisible(find.byKey(const Key('device-reminders')));
      await tester.tap(find.byKey(const Key('device-reminders')));
      await tester.pumpAndSettle();
      expect(store.state.remindersEnabled, isTrue);
      expect(local.permissionRequests, 1);
      expect(scheduler.registered, isTrue);
      expect(session.token, 'refresh-background');
      await tester.ensureVisible(find.text('60 min'));
      await tester.tap(find.text('60 min'));
      await tester.pumpAndSettle();
      expect(store.state.leadMinutes, 60);
      await tester.ensureVisible(find.byKey(const Key('device-exact')));
      await tester.tap(find.byKey(const Key('device-exact')));
      await tester.pumpAndSettle();
      expect(local.exactRequests, 1);

      // Tutto spento: dispositivo tolto dal server con la sua chiave, niente controllo in background né sessione.
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(api.removed, [
        {'address': 'device-2', 'key': 'phone-key'},
      ]);
      expect(device.registration, isNull);
      await tester.ensureVisible(find.byKey(const Key('device-reminders')));
      await tester.tap(find.byKey(const Key('device-reminders')));
      await tester.pumpAndSettle();
      expect(scheduler.registered, isFalse);
      expect(session.token, isNull);
    });

    testWidgets('cambiando lingua il telefono si registra di nuovo', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('English'));
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(api.registered.map((r) => r['language']), ['it', 'en']);
      expect(find.text('Phone notifications'), findsOneWidget);
    });

    testWidgets('senza Firebase sul server l’interruttore resta spento', (tester) async {
      api.android = false;
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('device-group'))).onChanged, isNull);
      expect(find.textContaining('Non attive su questo server'), findsOneWidget);
    });

    testWidgets('uscendo dall’account si spegne tutto', (tester) async {
      store.state = DeviceNotificationsState(remindersEnabled: true, reminders: {7: DateTime.utc(2027, 4, 10, 7)});
      session.token = 'refresh-background';
      scheduler.registered = true;
      device.registration = const PushRegistration(kind: 'Fcm', address: 'device-0', key: 'phone-key');
      final offline = memoryOfflineStore();
      await inFakeTime(tester, () => offline.setSetting('push_notifications', 'on'));
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), offline: offline, overrides: overrides);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Esci'));
      await tester.tap(find.text('Esci'));
      await tester.pumpAndSettle();

      expect(store.state.remindersEnabled, isFalse);
      expect(local.cancelled, contains(7));
      expect(scheduler.registered, isFalse);
      expect(session.token, isNull);
      // Tolto dal server senza sessione, con la chiave del telefono.
      expect(api.removed, [
        {'address': 'device-0', 'key': 'phone-key'},
      ]);
      expect(device.registration, isNull);
      expect(await inFakeTime(tester, () => offline.setting('push_notifications')), 'off');
    });

    testWidgets('nel browser solo le notifiche del gruppo', (tester) async {
      final browser = FakePushDevice(kind: 'Web', allow: false);
      await pumpApp(
        tester,
        size: mobileSize,
        storage: FakeTokenStorage('refresh'),
        overrides: [pushDeviceProvider.overrideWithValue(browser), pushApiProvider.overrideWithValue(api)],
      );
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Notifiche nel browser'), findsOneWidget);
      expect(find.byKey(const Key('device-reminders')), findsNothing);

      // Permesso negato: si spiega dove ridarlo.
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('push-refused')), findsOneWidget);
      expect(api.registered, isEmpty);

      // Permesso ridato dalle impostazioni del sito: spente e riaccese.
      browser.allow = true;
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('push-refused')), findsNothing);
      expect(api.registered.single, {'kind': 'Web', 'address': 'device-1', 'key': 'p256dh', 'auth': 'browser-auth', 'language': 'it'});

      // Clic su una notifica: l'app va alla pagina.
      browser.openedController.add('/notifications');
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);

      // Spente: tolte con il segreto del browser.
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('device-group')));
      await tester.tap(find.byKey(const Key('device-group')));
      await tester.pumpAndSettle();
      expect(api.removed.single, {'address': 'device-1', 'key': 'browser-auth'});
    });

    testWidgets('senza notifiche push la sezione non c’è', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.text('Notifiche sul telefono'), findsNothing);
      expect(find.text('Notifiche nel browser'), findsNothing);
    });
  });
}

/// Come il server: AES-256-GCM, IV di 12 byte davanti, in base64.
String _seal(Uint8List key, Map<String, dynamic> payload) {
  final iv = Uint8List.fromList(List.generate(12, (i) => 100 + i));
  final cipher = GCMBlockCipher(AESEngine())..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
  return base64.encode([...iv, ...cipher.process(Uint8List.fromList(utf8.encode(jsonEncode(payload))))]);
}
