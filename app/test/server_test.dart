import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:travel_planner/core/api/api_client.dart';
import 'package:travel_planner/core/config.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/map/offline_maps_io.dart';
import 'package:travel_planner/core/server/device_data.dart';
import 'package:travel_planner/core/server/server_address.dart';
import 'package:travel_planner/core/server/server_controller.dart';
import 'package:travel_planner/core/server/server_store.dart';
import 'package:travel_planner/features/auth/presentation/login_screen.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/application/push_notifications.dart';
import 'package:travel_planner/features/notifications/device/background_check.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/push.dart';
import 'package:travel_planner/features/server/server_screen.dart';
import 'package:travel_planner/features/trips/presentation/trips_screen.dart';

import 'device_notifications_test.dart' show FakeBackgroundSession, FakeLocalNotifications, FakePushApi, FakePushDevice, FakeScheduler;
import 'fakes_maps.dart';
import 'helpers.dart';

const _old = 'https://vecchio.example.com';
const _new = 'https://nuovo.example.com';

Matcher _problem(ServerProblem problem) => throwsA(isA<ServerException>().having((e) => e.problem, 'problem', problem));

class _LoggingServerStore extends MemoryServerStore {
  _LoggingServerStore(this.log, super.server);

  final List<String> log;

  @override
  Future<void> save(SavedServer server) async {
    log.add('salva ${server.address} pulizia=${server.cleanupPending}');
    await super.save(server);
  }
}

class _LoggingPushApi extends FakePushApi {
  _LoggingPushApi(this.log);

  final List<String> log;

  @override
  Future<void> remove(Map<String, dynamic> body) async {
    log.add('push tolto da $apiBaseUrl');
    await super.remove(body);
  }
}

class _LoggingAuthRepository extends FakeAuthRepository {
  _LoggingAuthRepository(this.log);

  final List<String> log;

  @override
  Future<void> logout(String? refreshToken) async => log.add('uscita da $apiBaseUrl');
}

/// Rete vera (verso questo PC) nei test che avviano un server: quelli dei widget la sostituiscono con una finta.
void _realNetwork() {
  final previous = HttpOverrides.current;
  HttpOverrides.global = null;
  addTearDown(() => HttpOverrides.global = previous);
}

void main() {
  tearDown(() => useApiBaseUrl(null));

  group('indirizzo', () {
    test('https se manca, solo il dominio', () {
      expect(parseServerAddress('viaggi.example.com'), 'https://viaggi.example.com');
      expect(parseServerAddress('  Viaggi.Example.com/ '), 'https://viaggi.example.com');
      expect(parseServerAddress('https://viaggi.example.com/#/trips/123?date=2027-04-10'), 'https://viaggi.example.com');
      expect(parseServerAddress('viaggi.example.com:8443'), 'https://viaggi.example.com:8443');
      expect(parseServerAddress('https://viaggi.example.com:443'), 'https://viaggi.example.com');
    });

    test('http solo verso il telefono o una rete privata', () {
      for (final ok in ['http://localhost:5147', 'http://127.0.0.1:5147', 'http://10.0.2.2:5147', 'http://192.168.1.20', 'http://172.20.0.3', 'http://[fd00::1]']) {
        expect(parseServerAddress(ok), ok);
      }
      for (final bad in ['http://viaggi.example.com', 'http://8.8.8.8', 'http://172.32.0.1', 'http://192.168.1.20.example.com', 'http://10.example.com', 'http://[2001:db8::1]']) {
        expect(() => parseServerAddress(bad), _problem(ServerProblem.insecure), reason: bad);
      }
    });

    test('non è un indirizzo', () {
      for (final bad in ['', '   ', 'https://', 'il mio server', 'ftp://viaggi.example.com', 'https://utente:password@viaggi.example.com', 'viaggi..example.com', '-viaggi.example.com']) {
        expect(() => parseServerAddress(bad), _problem(ServerProblem.invalid), reason: bad);
      }
    });
  });

  group('controllo', () {
    late HttpServer server;
    late void Function(HttpRequest request) answer;
    late String address;

    setUp(() async {
      _realNetwork();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      address = 'http://127.0.0.1:${server.port}';
      server.listen((request) => answer(request));
    });
    tearDown(() => server.close(force: true));

    void json(HttpRequest request, String body, [int status = 200]) => request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(body)
      ..close();

    test('Travel Planner risponde', () async {
      answer = (r) {
        expect(r.uri.path, '/api/version');
        expect(r.headers.value('authorization'), isNull);
        json(r, '{"name":"TravelPlanner.Api","version":"1.0.0.0"}');
      };
      expect(await checkServer(address), address);
    });

    test('un altro servizio, una pagina qualunque, un errore', () async {
      answer = (r) => json(r, '{"name":"CarTracking"}');
      await expectLater(checkServer(address), _problem(ServerProblem.notTravelPlanner));
      answer = (r) => r.response
        ..headers.contentType = ContentType.html
        ..write('<html></html>')
        ..close();
      await expectLater(checkServer(address), _problem(ServerProblem.notTravelPlanner));
      answer = (r) => json(r, '{}', 404);
      await expectLater(checkServer(address), _problem(ServerProblem.notTravelPlanner));
    });

    test('API ferma dietro il proxy, nessuno in ascolto', () async {
      answer = (r) => json(r, '{}', 502);
      await expectLater(checkServer(address), _problem(ServerProblem.unreachable));
      await server.close(force: true);
      await expectLater(checkServer(address), _problem(ServerProblem.unreachable));
    });

    test('un rimando a un altro dominio: si usa quello finale', () async {
      final target = 'http://localhost:${server.port}';
      answer = (r) => r.headers.host == 'localhost'
          ? json(r, '{"name":"TravelPlanner.Api"}')
          : (r.response
            ..statusCode = 302
            ..headers.set('location', '$target/api/version')
            ..close());
      expect(await checkServer(address), target);
    });

    test('le chiamate seguono il server scelto anche con un client già creato', () async {
      final hosts = <String>[];
      answer = (r) {
        hosts.add('${r.headers.host}:${r.headers.port}');
        json(r, '{}');
      };
      final Dio dio = createDio();
      useApiBaseUrl(address);
      await dio.get<Object?>('/api/version');
      expect(hosts, ['127.0.0.1:${server.port}']);
    });
  });

  group('all’avvio', () {
    test('indirizzo salvato', () async {
      expect(await prepareServer(MemoryServerStore(), wipe: () async => fail('niente da pulire')), isNull);
      expect(await prepareServer(MemoryServerStore(const SavedServer(address: _old)), wipe: () async => fail('niente da pulire')), _old);
      expect(apiBaseUrl, _old);
    });

    test('dopo un cambio la pulizia finisce prima di usare il server nuovo', () async {
      final store = MemoryServerStore(const SavedServer(address: _new, cleanupPending: true));
      var wiped = false;
      final address = await prepareServer(store, wipe: () async {
        expect(apiBaseUrl, isNot(_new));
        wiped = true;
      });
      expect((wiped, address, apiBaseUrl, store.server.cleanupPending), (true, _new, _new, false));
    });

    test('pulizia non riuscita: nessun server, si riprova', () async {
      final store = MemoryServerStore(const SavedServer(address: _new, cleanupPending: true));
      expect(await prepareServer(store, wipe: () async => throw const FileSystemException('occupato')), isNull);
      expect(store.server.cleanupPending, isTrue);
      expect(apiBaseUrl, isNot(_new));
    });

    test('la pulizia toglie tutto tranne lingua e tema', () async {
      final offline = memoryOfflineStore();
      await offline.write('/api/trips', []);
      await offline.enqueue(tripId: 't', method: 'PATCH', path: '/x', label: 'x');
      await offline.enqueueUpload(tripId: 't', fileName: 'a.jpg', bytes: [1]);
      for (final key in ['language', 'theme', 'push_notifications', 'journeyWizard']) {
        await offline.setSetting(key, 'x');
      }
      final maps = MemoryOfflineMapStore()..areas['t'] = _area;
      var secrets = 1;
      await wipeServerData(offline, maps, wipeSecrets: () async => secrets = 0);
      expect(secrets, 0);
      expect(await offline.read('/api/trips'), isNull);
      expect([await offline.pending(), await offline.pendingUploads()], [isEmpty, isEmpty]);
      expect([for (final key in ['language', 'theme', 'push_notifications', 'journeyWizard']) await offline.setting(key)], ['x', 'x', null, null]);
      expect(maps.areas, isEmpty);
    });

    test('mappe su disco cancellate, anche quelle a metà', () async {
      final root = await Directory.systemTemp.createTemp('mappe');
      addTearDown(() async => await root.exists() ? root.delete(recursive: true) : null);
      final maps = FileOfflineMapStore(() async => Directory(p.join(root.path, 'offline_maps')));
      await maps.deleteAll();
      for (final id in ['a', 'b']) {
        final writer = await maps.begin(id);
        await writer.commit(_area);
      }
      await (await maps.begin('c')).abort();
      await Directory(p.join(root.path, 'offline_maps', 'd.part')).create();
      expect(await maps.area('a'), isNotNull);
      await maps.deleteAll();
      expect(await Directory(p.join(root.path, 'offline_maps')).exists(), isFalse);
      expect(await maps.area('a'), isNull);
    });

    test('controllo in background: senza server o a metà di un cambio non chiama nessuno', () async {
      for (final server in [const SavedServer(), const SavedServer(address: _new, cleanupPending: true)]) {
        final session = FakeBackgroundSession()..token = 'refresh-background';
        await runBackgroundCheck(
          server: MemoryServerStore(server),
          store: MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true)),
          session: session,
          notifications: FakeLocalNotifications(),
        );
        expect(session.reads, 0);
      }
    });

    test('controllo in background: chiama il server scelto', () async {
      _realNetwork();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final paths = <String>[];
      server.listen((r) {
        paths.add(r.uri.path);
        r.response
          ..statusCode = 401
          ..close();
      });
      final session = FakeBackgroundSession()..token = 'refresh-background';
      await runBackgroundCheck(
        server: MemoryServerStore(SavedServer(address: 'http://127.0.0.1:${server.port}')),
        store: MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true)),
        session: session,
        notifications: FakeLocalNotifications(),
      );
      expect(paths, ['/api/auth/refresh']);
      expect(session.token, isNull);
    });
  });

  group('nell’app', () {
    late List<String> log;
    late _LoggingServerStore store;
    late FakePushDevice device;
    late MemoryOfflineMapStore maps;
    late FakeBackgroundSession background;
    ServerProblem? problem;

    setUp(() {
      log = [];
      store = _LoggingServerStore(log, const SavedServer(address: _old));
      device = FakePushDevice();
      maps = MemoryOfflineMapStore()..areas['t-roma'] = _area;
      background = FakeBackgroundSession();
      problem = null;
    });

    List<Override> overrides({String? current = _old, bool restarts = true}) {
      useApiBaseUrl(current);
      return [
        serverChoiceSupportedProvider.overrideWithValue(true),
        startupServerProvider.overrideWithValue(current),
        serverStoreProvider.overrideWithValue(store),
        serverCheckerProvider.overrideWithValue((address) async {
          log.add('controlla $address');
          if (problem case final problem?) throw ServerException(problem);
          return address;
        }),
        deviceDataWiperProvider.overrideWithValue(() async {
          log.add('pulizia');
          background.token = null;
          device.registration = null;
        }),
        appRestarterProvider.overrideWithValue(() async => restarts ? log.add('riavvio') : throw StateError('canale assente')),
        deviceNotificationsSupportedProvider.overrideWithValue(true),
        localNotificationsProvider.overrideWithValue(FakeLocalNotifications()),
        deviceNotificationsStoreProvider.overrideWithValue(MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true))),
        backgroundSchedulerProvider.overrideWithValue(FakeScheduler()),
        backgroundSessionProvider.overrideWithValue(background..token = 'refresh-background'),
        backgroundSessionIssuerProvider.overrideWithValue(() async => 'refresh-background'),
        backgroundSessionRevokerProvider.overrideWithValue((token) async => log.add('background chiuso su $apiBaseUrl')),
        pushDeviceProvider.overrideWithValue(device),
        pushApiProvider.overrideWithValue(_LoggingPushApi(log)),
      ];
    }

    Future<void> submit(WidgetTester tester, String address, {bool dialog = false}) async {
      await tester.enterText(find.byKey(const Key('server-address')), address);
      await tester.tap(find.byKey(const Key('server-submit')));
      if (dialog) {
        await _pumpDialog(tester);
      } else {
        await tester.pumpAndSettle();
      }
    }

    Future<void> openFromAccount(WidgetTester tester) async {
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-server')));
      await tester.tap(find.byKey(const Key('account-server')));
      await tester.pumpAndSettle();
      expect(find.byType(ServerScreen), findsOneWidget);
    }

    testWidgets('primo avvio: prima il server, poi l’accesso', (tester) async {
      store.server = const SavedServer();
      await pumpApp(tester, size: mobileSize, maps: maps, overrides: overrides(current: null));
      expect(find.byType(ServerScreen), findsOneWidget);
      expect(find.text('Annulla'), findsNothing);

      await submit(tester, 'due parole');
      expect(find.byKey(const Key('server-error')), findsOneWidget);
      expect(log, isEmpty);

      problem = ServerProblem.unreachable;
      await submit(tester, 'nuovo.example.com');
      expect(find.textContaining('Il server non risponde'), findsOneWidget);
      expect(store.server.address, isNull);

      problem = null;
      log.clear();
      await submit(tester, 'nuovo.example.com');
      expect(log, ['controlla $_new', 'pulizia', 'salva $_new pulizia=false']);
      expect(apiBaseUrl, _new);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Server: nuovo.example.com'), findsOneWidget);
    });

    testWidgets('cambio dall’account: tutto quello che è del vecchio server va al vecchio, poi si riavvia', (tester) async {
      device.registration = const PushRegistration(kind: 'Fcm', address: 'device-0', key: 'phone-key');
      final storage = FakeTokenStorage('refresh');
      await pumpApp(tester, size: mobileSize, maps: maps, auth: _LoggingAuthRepository(log), storage: storage, overrides: overrides());
      await openFromAccount(tester);
      await submit(tester, 'nuovo.example.com');

      expect(log.first, 'controlla $_new');
      expect(log.sublist(log.length - 3), ['salva $_new pulizia=true', 'pulizia', 'riavvio']);
      expect(log.sublist(1, log.length - 3), unorderedEquals(['uscita da $_old', 'push tolto da $_old', 'background chiuso su $_old']));
      // Il nuovo indirizzo vale solo dal riavvio.
      expect(apiBaseUrl, _old);
      expect([storage.token, background.token, device.registration], [null, null, null]);
      expect(maps.areas, isEmpty);
    });

    testWidgets('server nuovo che non va bene: non si tocca niente', (tester) async {
      final storage = FakeTokenStorage('refresh');
      await pumpApp(tester, size: mobileSize, maps: maps, auth: _LoggingAuthRepository(log), storage: storage, overrides: overrides());
      await openFromAccount(tester);
      problem = ServerProblem.notTravelPlanner;
      await submit(tester, 'nuovo.example.com');
      expect(find.textContaining('non c\'è un server Travel Planner'), findsOneWidget);
      expect(log, ['controlla $_new']);
      expect(storage.token, 'refresh');
      expect(maps.areas, isNotEmpty);

      await tester.ensureVisible(find.text('Annulla'));
      await tester.tap(find.text('Annulla'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-server')), findsOneWidget);
    });

    testWidgets('modifiche non inviate e server attuale fermo: si chiede conferma', (tester) async {
      final offline = memoryOfflineStore();
      await pumpApp(tester, size: mobileSize, maps: maps, storage: FakeTokenStorage('refresh'), offline: offline, serverProbe: () async => false, overrides: overrides());
      await openFromAccount(tester);
      await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'PATCH', path: '/x', label: 'x'));

      await submit(tester, 'nuovo.example.com', dialog: true);
      expect(find.text('Cambiare server senza inviare le modifiche?'), findsOneWidget);
      await tester.tap(find.text('Annulla').last);
      await tester.pumpAndSettle();
      expect(log, ['controlla $_new']);

      await submit(tester, 'nuovo.example.com', dialog: true);
      await tester.tap(find.text('Cambia comunque'));
      await _pumpDialog(tester);
      expect(find.text('Il server attuale non risponde'), findsOneWidget);
      expect(find.textContaining('vecchio.example.com'), findsWidgets);
      expect(log, isNot(contains('riavvio')));
      await tester.tap(find.text('Cambia comunque'));
      await tester.pumpAndSettle();
      expect(log.last, 'riavvio');
    });

    testWidgets('dall’accesso; lo stesso indirizzo non cambia niente', (tester) async {
      await pumpApp(tester, size: mobileSize, maps: maps, overrides: overrides());
      log.clear();
      await tester.ensureVisible(find.byKey(const Key('login-server')));
      await tester.tap(find.byKey(const Key('login-server')));
      await tester.pumpAndSettle();
      await submit(tester, 'https://vecchio.example.com/');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(log, ['controlla $_old']);
    });

    testWidgets('riavvio non riuscito: si dice di riaprire l’app', (tester) async {
      await pumpApp(tester, size: mobileSize, maps: maps, storage: FakeTokenStorage('refresh'), overrides: overrides(restarts: false));
      await openFromAccount(tester);
      await submit(tester, 'nuovo.example.com');
      expect(find.textContaining('chiudi l\'app e riaprila'), findsOneWidget);
      expect(store.server.cleanupPending, isTrue);
    });

    testWidgets('“Esci” cancella anche le mappe scaricate', (tester) async {
      await pumpApp(tester, size: mobileSize, maps: maps, storage: FakeTokenStorage('refresh'), overrides: overrides());
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Esci'));
      await tester.tap(find.text('Esci'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(maps.areas, isEmpty);
      expect(store.server.address, _old);
    });

    testWidgets('sul web niente scelta del server', (tester) async {
      await pumpApp(tester, size: mobileSize);
      expect(find.byKey(const Key('login-server')), findsNothing);
    });

    testWidgets('sul web l’account non mostra il server', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'));
      expect(find.byType(TripsScreen), findsOneWidget);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-server')), findsNothing);
    });
  });
}

/// Apertura di un dialogo: dietro il pulsante mostra ancora l'attesa, quindi l'animazione non finisce mai.
Future<void> _pumpDialog(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

final _area = OfflineArea(
  tripId: 't-roma',
  points: const [LatLng(41.9, 12.5)],
  tiles: 1,
  bytes: 1,
  tileCompression: 1,
  downloadedAt: DateTime(2027, 4, 1),
);
