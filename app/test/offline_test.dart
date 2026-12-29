import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/core/api/api_client.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/core/offline/offline_files.dart';
import 'package:travel_planner/core/offline/offline_interceptor.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/trips/application/offline_sync.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';

import 'fake_server.dart';
import 'fakes_maps.dart';
import 'helpers.dart';

/// Archivio dei file in cui la scrittura dura (un file grande sul telefono).
class _SlowFiles extends MemoryOfflineFiles {
  final started = Completer<void>();
  final go = Completer<void>();

  @override
  Future<void> write(String name, List<int> bytes) async {
    started.complete();
    await go.future;
    await super.write(name, bytes);
  }
}

void main() {
  group('modifiche offline sul viaggio salvato', () {
    test('orari a cascata come il server: partenza dall’hotel, attesa per l’orario fisso, arrivo', () {
      final stops = stopsOf(tripJson());
      // 9:00 + 10 min dall'hotel = 9:10, Colosseo fino alle 10:10; +15 = 10:25, attesa fino alle 11:00, Fori fino alle 11:30, +20 = 11:50.
      expect([for (final s in stops) (s['arrivalMinute'], s['waitMinutes'])], [(550, 0), (660, 35), (710, 0)]);
      expect((tripJson()['days'] as List).first['end']['minute'], 710 + 45 + 12);
    });

    test('dettagli della tappa: durata più lunga fa arrivare in ritardo all’orario fisso', () {
      final edit = applyOffline(tripJson(), 'PUT', '/api/trips/t-1/stops/s-1',
          {'name': 'Colosseo', 'durationMinutes': 120, 'fixedTime': null, 'notes': '  Ingresso Stern ', 'openingHours': null})!;
      final stops = stopsOf(edit.trip);
      expect(stops[0]['notes'], 'Ingresso Stern');
      expect((stops[1]['arrivalMinute'], stops[1]['lateMinutes']), (685, 25));
      expect(edit.label, 'Modifica della tappa “Colosseo”');
    });

    test('eliminare una tappa toglie la tratta che partiva da lì (va ricalcolata online)', () {
      final edit = applyOffline(tripJson(), 'DELETE', '/api/trips/t-1/stops/s-2', null)!;
      final stops = stopsOf(edit.trip);
      expect([for (final s in stops) s['id']], ['s-1', 's-3']);
      expect(stops[1]['leg'], isNull);
      expect(stops[1]['arrivalMinute'], 610);
    });

    test('giornata: titolo e ora di partenza sì, mezzo o partenza diversi no', () {
      final edit = applyOffline(tripJson(), 'PATCH', '/api/trips/t-1/days/d-1',
          {'title': 'Roma barocca', 'notes': '', 'startTime': '08:30', 'defaultMode': 'Walk', 'start': {'kind': 'Auto'}, 'end': {'kind': 'Auto'}})!;
      final day = (edit.trip['days'] as List).first;
      expect((day['title'], day['notes'], day['start']['minute'], day['stops'][0]['arrivalMinute']), ('Roma barocca', null, 510, 520));

      expect(applyOffline(tripJson(), 'PATCH', '/api/trips/t-1/days/d-1', {'title': 'x', 'startTime': '09:00', 'defaultMode': 'Car'}), isNull);
      expect(applyOffline(tripJson(), 'PATCH', '/api/trips/t-1/days/d-1', {'title': 'x', 'startTime': '09:00', 'start': {'kind': 'None'}}), isNull);
    });

    test('aggiunte, spostamenti e tratte richiedono la connessione', () {
      expect(applyOffline(tripJson(), 'POST', '/api/trips/t-1/days/d-1/stops', {'placeId': 'p-1'}), isNull);
      expect(applyOffline(tripJson(), 'POST', '/api/trips/t-1/stops/s-1/move', {'position': 2}), isNull);
      expect(applyOffline(tripJson(), 'PUT', '/api/trips/t-1/stops/s-1/leg', {'mode': 'Car'}), isNull);
    });
  });

  group('client con cache e coda offline', () {
    late FakeServer server;
    late OfflineStore store;
    late ProviderContainer container;
    late TripsRepository trips;

    setUp(() {
      server = FakeServer();
      store = memoryOfflineStore();
      container = ProviderContainer(overrides: [
        offlineStoreProvider.overrideWithValue(store),
        serverProbeProvider.overrideWithValue(() async => server.online),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
      ]);
      container.read(apiClientProvider).httpClientAdapter = server;
      trips = TripsRepository(container.read(apiClientProvider));
    });

    tearDown(() => container.dispose());

    test('senza rete il viaggio aperto prima si legge dal dispositivo', () async {
      await trips.get('t-1');
      server.online = false;

      final trip = await trips.get('t-1');
      expect(trip.days.single.stops.map((s) => s.name), ['Colosseo', 'Fori Imperiali', 'Pantheon']);
      expect(container.read(connectivityProvider), NetworkStatus.offline);

      // Un viaggio mai aperto non c'è: il messaggio lo spiega.
      expect(() => trips.get('t-2'), throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('non sono salvati sul dispositivo'))));
    });

    test('senza rete resta l’ultima previsione meteo scaricata', () async {
      server.handle = (_) => (200, {
            'available': true,
            'source': 'Open-Meteo.com',
            'days': [
              {'dayId': 'd-1', 'date': '2027-04-10', 'place': 'Colosseo', 'code': 0, 'temperatureMax': 22.0, 'temperatureMin': 13.0},
            ],
          });
      await trips.weather('t-1');
      server.online = false;

      expect((await trips.weather('t-1')).forDay('d-1')!.temperatureMax, 22);
    });

    test('C-205: senza rete resta l’ultimo elenco delle foto, anche "foto spente"', () async {
      server.handle = (_) => (200, {'available': false, 'albumUrl': null, 'maxBytes': 0, 'photos': <Object>[]});
      await trips.photos('t-1');
      server.online = false;

      expect((await trips.photos('t-1')).available, isFalse);
    });

    test('senza rete resta la prima pagina della cronologia, non le altre', () async {
      server.handle = (_) => (200, {
            'entries': [
              {'version': 9, 'at': '2027-04-02T16:12:00Z', 'userId': 'u-1', 'userName': 'Anna', 'kind': 'Stop', 'action': 'Deleted', 'subject': 'Colosseo', 'dates': <Object>[], 'count': 1},
            ],
            'before': 9,
          });
      await trips.history('t-1');
      await trips.history('t-1', before: 9);
      server.online = false;

      expect((await trips.history('t-1')).entries.single.subject, 'Colosseo');
      expect(() => trips.history('t-1', before: 9), throwsA(isA<ApiException>()));
    });

    test('modifica offline: subito visibile, in coda e inviata al ritorno della rete con la versione di partenza', () async {
      await trips.get('t-1');
      server.online = false;

      final edited = await trips.updateStop('t-1', 's-1', name: 'Colosseo', durationMinutes: 120, notes: 'Ingresso Stern', baseVersion: 5);
      expect(edited.days.single.stops.first.notes, 'Ingresso Stern');
      expect(edited.days.single.stops[1].lateMinutes, 25);
      expect((await trips.get('t-1')).days.single.stops.first.durationMinutes, 120, reason: 'il salvato contiene la modifica');
      final pending = await store.pending();
      expect(pending.single.label, 'Modifica della tappa “Colosseo”');
      expect(server.requests.where((r) => r.$1 == 'PUT'), isEmpty);

      // Il controllo periodico ritrova il server: la coda parte da sola.
      server.handle = (_) => (200, tripJson(version: 6));
      container.read(offlineSyncProvider);
      server.online = true;
      await container.read(connectivityProvider.notifier).checkNow();
      await pumpEventQueue();

      final put = server.requests.singleWhere((r) => r.$1 == 'PUT');
      expect(put.$2, '/api/trips/t-1/stops/s-1');
      expect((put.$3! as Map)['baseVersion'], 5);
      expect(await store.pending(), isEmpty);
      expect(container.read(offlineSyncProvider)?.sent, 1);
      expect((await store.read(tripCacheKey('t-1')))!.data, containsPair('version', 6));
    });

    test('una modifica offline in conflitto si scarta e si segnala con il motivo del server', () async {
      await trips.get('t-1');
      server.online = false;
      await trips.updateStop('t-1', 's-2', name: 'Foro Romano', durationMinutes: 30, fixedTime: '11:00', baseVersion: 5);
      await trips.deleteStop('t-1', 's-3');

      server
        ..online = true
        ..handle = (o) => o.method == 'PUT'
            ? (409, {'title': 'Marco Rossi ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.'})
            : (200, tripJson(version: 7));
      await container.read(offlineSyncProvider.notifier).flush();

      final report = container.read(offlineSyncProvider)!;
      expect(report.sent, 1);
      expect(report.rejected.single.$1, 'Modifica della tappa “Foro Romano”');
      expect(report.rejected.single.$2, startsWith('Marco Rossi ha appena modificato'));
      expect(await store.pending(), isEmpty);
    });

    test('con l’API ferma dietro il proxy si usa il viaggio salvato, come senza rete', () async {
      await trips.get('t-1');
      server.handle = (_) => (502, const ProxyError('Bad Gateway'));

      final trip = await trips.get('t-1');
      expect(trip.days.single.stops.first.name, 'Colosseo');
      expect(container.read(connectivityProvider), NetworkStatus.offline);

      // Anche un 503 del proxy (pagina di testo); quello dell'API (JSON) resta un errore normale.
      container.read(connectivityProvider.notifier).reportOnline();
      server.handle = (_) => (503, const ProxyError('Service Unavailable'));
      expect((await trips.get('t-1')).days.single.stops.first.name, 'Colosseo');
      expect(container.read(connectivityProvider), NetworkStatus.offline);
      container.read(connectivityProvider.notifier).reportOnline();
      server.handle = (_) => (503, {'title': 'Immich non risponde: riprova più tardi.'});
      await expectLater(trips.photos('t-1'), throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 503)));
      expect(container.read(connectivityProvider), NetworkStatus.online);
    });

    test('la coda resta intatta con l’API ferma, troppe richieste, un errore del server o la sessione da rinnovare', () async {
      await trips.get('t-1');
      server.online = false;
      await trips.updateStop('t-1', 's-1', name: 'Colosseo', durationMinutes: 120, baseVersion: 5);
      await trips.deleteStop('t-1', 's-3');
      server.online = true;

      for (final (status, body) in <(int, Object?)>[
        (502, const ProxyError('Bad Gateway')),
        (504, const ProxyError('Gateway Timeout')),
        (503, const ProxyError('Service Unavailable')),
        (429, {'title': 'Troppe richieste'}),
        (500, {'title': 'Errore interno'}),
        (401, {'title': 'Sessione non valida.'}),
      ]) {
        server.handle = (_) => (status, body);
        await container.read(offlineSyncProvider.notifier).flush();
        await pumpEventQueue();
        expect((await store.pending()).length, 2, reason: '$status: le modifiche restano in coda');
        expect(container.read(offlineSyncProvider)?.rejected ?? [], isEmpty, reason: '$status: niente segnalato come rifiutato');
      }

      // Quando l'API torna, partono tutte, nell'ordine.
      server.handle = (_) => (200, tripJson(version: 7));
      await container.read(offlineSyncProvider.notifier).flush();
      await pumpEventQueue();
      expect(await store.pending(), isEmpty);
      expect(container.read(offlineSyncProvider)?.sent, 2);
      final writes = server.requests.where((r) => r.$1 != 'GET').toList();
      expect(writes.skip(writes.length - 2).map((r) => r.$1), ['PUT', 'DELETE']);
    });

    /// Sessione da rinnovare: il server accetta solo il token nuovo, poi risponde con [then].
    void expiredThen((int, Object?) Function(RequestOptions) then) => server.handle =
        (o) => o.headers['Authorization'] == 'Bearer access' ? then(o) : (401, {'title': 'Sessione scaduta.'});

    test('un errore subito dopo il rinnovo della sessione arriva a chi ha chiesto, e l’app continua', () async {
      for (final status in [404, 409, 500]) {
        container.dispose();
        container = ProviderContainer(overrides: [
          offlineStoreProvider.overrideWithValue(store),
          serverProbeProvider.overrideWithValue(() async => server.online),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          tokenStorageProvider.overrideWithValue(FakeTokenStorage('vecchio')),
        ]);
        container.read(apiClientProvider).httpClientAdapter = server;
        trips = TripsRepository(container.read(apiClientProvider));
        expiredThen((_) => (status, {'title': 'Rifiutata'}));
        await expectLater(trips.get('t-1').timeout(const Duration(seconds: 5)),
            throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', status)));
        expiredThen((_) => (200, tripJson()));
        expect((await trips.get('t-1').timeout(const Duration(seconds: 5))).id, 't-1');
      }
    });

    test('un allegato con la sessione da rinnovare parte lo stesso', () async {
      container.dispose();
      container = ProviderContainer(overrides: [
        offlineStoreProvider.overrideWithValue(store),
        serverProbeProvider.overrideWithValue(() async => server.online),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        tokenStorageProvider.overrideWithValue(FakeTokenStorage('vecchio')),
      ]);
      container.read(apiClientProvider).httpClientAdapter = server;
      trips = TripsRepository(container.read(apiClientProvider));
      expiredThen((_) => (200, tripJson()));
      await trips.uploadAttachment('t-1', bytes: [1, 2, 3], fileName: 'a.jpg').timeout(const Duration(seconds: 5));
      expect(server.requests.where((r) => r.$1 == 'POST'), hasLength(2));
    });

    test('dopo un errore passeggero la coda riparte da sola', () async {
      final sync = container.read(offlineSyncProvider.notifier);
      await pumpEventQueue();
      for (final status in [429, 500, 503]) {
        await store.enqueue(tripId: 't-1', method: 'DELETE', path: '/api/trips/t-1/expenses/e-1', label: 'Spesa');
        server.handle = (_) => (status, {'title': 'Riprova'});
        await sync.flush();
        expect(await store.pending(), hasLength(1), reason: '$status');
        expect(container.read(queueProblemsProvider).changes.values, ['Riprova']);
        server.handle = (_) => (200, tripJson());
        sync.retryAfter(const Duration(milliseconds: 10));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(await store.pending(), isEmpty, reason: '$status');
      }
    });

    test('una modifica che non riesce ferma quelle dello stesso viaggio, non le altre né le foto; si può scartare', () async {
      await store.enqueue(tripId: 't-1', method: 'DELETE', path: '/api/trips/t-1/expenses/rotta', label: 'Rotta');
      await store.enqueue(tripId: 't-1', method: 'DELETE', path: '/api/trips/t-1/expenses/dopo', label: 'Dopo');
      await store.enqueue(tripId: 't-2', method: 'DELETE', path: '/api/trips/t-2/expenses/altra', label: 'Altra');
      await store.enqueueUpload(tripId: 't-1', fileName: 'scontrino.jpg', bytes: [1], links: {'expenseId': 'dopo'});
      await store.enqueueUpload(tripId: 't-1', fileName: 'foto.jpg', bytes: [1], kind: PendingUpload.photo);
      await store.enqueueUpload(tripId: 't-2', fileName: 'scontrino2.jpg', bytes: [1]);
      server.handle = (o) => o.path.endsWith('/rotta') || o.path.endsWith('/photos') ? (500, {'title': 'Guasto'}) : (200, tripJson());
      final sync = container.read(offlineSyncProvider.notifier);
      await sync.flush();
      expect([for (final c in await store.pending()) c.label], ['Rotta', 'Dopo']);
      expect([for (final u in await store.pendingUploads()) u.fileName], ['scontrino.jpg', 'foto.jpg'], reason: 'lo scontrino aspetta la sua spesa');

      await sync.discard((await store.pending()).first);
      await sync.flush();
      // L'invio chiesto mentre un altro è in corso si ripete da solo alla fine.
      for (var i = 0; i < 50 && (await store.pendingUploads()).length > 1; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(await store.pending(), isEmpty);
      expect([for (final u in await store.pendingUploads()) u.fileName], ['foto.jpg']);
    });

    test('una modifica nuova non scavalca quella dello stesso viaggio rimasta in coda', () async {
      await trips.get('t-1');
      server.online = false;
      await trips.updateStop('t-1', 's-1', name: 'Vecchia', durationMinutes: 90, baseVersion: 5);
      server.online = true;
      container.read(connectivityProvider.notifier).reportOnline();
      server.handle = (_) => (500, {'title': 'Guasto'});
      final sync = container.read(offlineSyncProvider.notifier);
      await sync.flush();

      server.handle = (_) => (200, tripJson(version: 6));
      await trips.updateStop('t-1', 's-1', name: 'Nuova', durationMinutes: 60, baseVersion: 5);
      for (var i = 0; i < 50 && (await store.pending()).isNotEmpty; i++) {
        await sync.flush();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await store.pending(), isEmpty);
      expect((server.requests.lastWhere((r) => r.$1 == 'PUT').$3 as Map)['name'], 'Nuova');
    });

    test('la coda dice da quanto è fatta la modifica, con lo stesso identificativo a ogni tentativo', () async {
      await trips.get('t-1');
      server.online = false;
      await trips.deleteStop('t-1', 's-3');
      server.online = true;
      final sent = <Map<String, dynamic>>[];
      server.handle = (o) {
        if (o.method == 'DELETE') sent.add(Map.of(o.headers));
        return o.method == 'DELETE' && sent.length == 1 ? (500, {'title': 'Guasto'}) : (200, tripJson());
      };
      container.read(connectivityProvider.notifier).reportOnline();
      await container.read(offlineSyncProvider.notifier).flush();
      await container.read(offlineSyncProvider.notifier).flush();
      expect(sent, hasLength(2));
      expect(sent.first[requestKeyHeader], isNotNull);
      expect(sent.last[requestKeyHeader], sent.first[requestKeyHeader]);
      expect(int.parse('${sent.last[editAgeHeader]}'), inInclusiveRange(0, 5));
      expect(sent.last[baseVersionHeader], '${tripJson()['version']}', reason: 'l’eliminazione dice che cosa aveva davanti');
    });

    test('risposta persa: ripremere «Salva» manda lo stesso identificativo, una modifica diversa no', () async {
      final keys = <Object?>[];
      var answer = false;
      server.handle = (o) {
        keys.add(o.headers[requestKeyHeader]);
        return answer ? (200, tripJson()) : (502, null);
      };
      Future<void> add(String place) async {
        // Un 502 porta l'app offline: per ripetere la persona aspetta che torni la rete.
        container.read(connectivityProvider.notifier).reportOnline();
        try {
          await trips.addStopFromPlace('t-1', 'd-1', place);
        } on ApiException {
          // Attesa.
        }
      }

      await add('p-1');
      await add('p-1');
      await add('p-2');
      answer = true;
      await add('p-1');
      await add('p-1');
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
      expect(keys[3], keys[0]);
      expect(keys[4], isNot(keys[0]), reason: 'dopo una risposta è un’aggiunta nuova');
    });

    test('server più vecchio dell’app: la modifica aspetta; elemento eliminato: si scarta', () async {
      final sync = container.read(offlineSyncProvider.notifier);
      await store.enqueue(tripId: 't-1', method: 'PUT', path: '/api/trips/t-1/nuova', label: 'Nuova');
      server.handle = (_) => (404, {'title': 'Chiamata non disponibile.', 'code': 'unknown-route'});
      await sync.flush();
      expect(await store.pending(), hasLength(1));
      server.handle = (_) => (404, null);
      await sync.flush();
      expect(await store.pending(), isEmpty);
      expect(container.read(offlineSyncProvider)!.rejected.single.$1, 'Nuova');
    });

    test('la coda resta sullo schermo finché non è partita, anche a metà invio', () async {
      await trips.get('t-1');
      server.online = false;
      await trips.updateStop('t-1', 's-1', name: 'Anfiteatro', durationMinutes: 60);
      await Future.wait([
        trips.updateStop('t-1', 's-2', name: 'Foro', durationMinutes: 30, fixedTime: '11:00'),
        trips.updateStop('t-1', 's-3', name: 'Rotonda', durationMinutes: 45),
      ]);
      List<String> names(Trip t) => [for (final s in t.days.single.stops) s.name];
      expect(names(await trips.get('t-1')), ['Anfiteatro', 'Foro', 'Rotonda'], reason: 'modifiche ravvicinate');

      server
        ..online = true
        ..handle = (o) {
          if (o.method == 'GET' || !o.path.endsWith('s-1')) return o.method == 'GET' ? (200, tripJson()) : (500, {'title': 'Guasto'});
          return (200, tripJson(version: 6));
        };
      container.read(connectivityProvider.notifier).reportOnline();
      await container.read(offlineSyncProvider.notifier).flush();
      expect(await store.pending(), hasLength(2));
      expect(names(await trips.get('t-1')).skip(1), ['Foro', 'Rotonda']);

      // Una modifica nuova si mette in fila dietro a quelle che aspettano.
      final edited = await trips.updateStop('t-1', 's-3', name: 'Pantheon di Agrippa', durationMinutes: 45);
      expect(names(edited).last, 'Pantheon di Agrippa');
      expect(await store.pending(), hasLength(3));
    });

    test('check-in e bagagli cambiati offline si vedono, e la modifica dopo non li cancella', () {
      final trip = tripJson()
        ..['journeys'] = [
          {
            'id': 'j-1',
            'legs': [
              {'id': 'l-1', 'kind': 'Flight', 'from': {'name': 'A', 'latitude': 1.0, 'longitude': 1.0}, 'to': {'name': 'B', 'latitude': 2.0, 'longitude': 2.0}, 'passengerIds': <String>[]},
            ],
          },
        ];
      final leg = (((trip['journeys'] as List).single as Map)['legs'] as List).single as Map;
      final edit = applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/l-1',
          {...leg.cast<String, dynamic>(), 'checkInHours': 24, 'checkInUrl': 'https://volo.example', 'baggageAllowance': '10 kg'})!;
      final after = (((edit.trip['journeys'] as List).single as Map)['legs'] as List).single as Map;
      expect((after['checkInHours'], after['checkInUrl'], after['baggageAllowance']), (24, 'https://volo.example', '10 kg'));
    });

    test('un file che si sta ancora scrivendo non si scarta: parte al giro dopo', () async {
      final files = _SlowFiles();
      final slow = memoryOfflineStore(files: files);
      final other = ProviderContainer(overrides: [
        offlineStoreProvider.overrideWithValue(slow),
        serverProbeProvider.overrideWithValue(() async => true),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
      ]);
      addTearDown(other.dispose);
      other.read(apiClientProvider).httpClientAdapter = server;
      server.handle = (_) => (200, tripJson());

      final queued = slow.enqueueUpload(tripId: 't-1', fileName: 'scontrino.jpg', bytes: [1, 2, 3]);
      await files.started.future;
      await other.read(offlineSyncProvider.notifier).flush();
      expect(server.requests, isEmpty);
      files.go.complete();
      await queued;
      expect(await slow.pendingUploads(), hasLength(1));
      await other.read(offlineSyncProvider.notifier).flush();
      expect(server.requests.where((r) => r.$2.endsWith('/attachments')), hasLength(1));
      expect(await slow.pendingUploads(), isEmpty);
    });

    test('uscendo e rientrando senza chiudere l’app i viaggi si riscaricano per l’uso offline', () async {
      final storage = FakeTokenStorage('refresh');
      final again = ProviderContainer(overrides: [
        offlineStoreProvider.overrideWithValue(store),
        serverProbeProvider.overrideWithValue(() async => true),
        offlineMapStoreProvider.overrideWithValue(MemoryOfflineMapStore()),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        tokenStorageProvider.overrideWithValue(storage),
      ]);
      addTearDown(again.dispose);
      again.read(apiClientProvider).httpClientAdapter = server;
      final date = DateTime.now().add(const Duration(days: 10)).toIso8601String().substring(0, 10);
      server.handle = (o) => o.path == '/api/trips'
          ? (200, [{'id': 't-1', 'name': 'Roma', 'startDate': date, 'endDate': date, 'dayCount': 1, 'stopCount': 3, 'memberCount': 1, 'role': 'Owner'}])
          : (200, tripJson());

      Future<bool> prefetched() async {
        again.invalidate(tripsProvider);
        final sub = again.listen(offlinePrefetchProvider, (_, _) {});
        await again.read(offlinePrefetchProvider.future);
        sub.close();
        await pumpEventQueue();
        return await store.read(tripCacheKey('t-1')) != null;
      }

      again.read(authControllerProvider);
      await pumpEventQueue();
      expect(await prefetched(), isTrue);
      await again.read(authControllerProvider.notifier).logout();
      expect(await store.read(tripCacheKey('t-1')), isNull);
      storage.token = 'refresh';
      await again.read(authControllerProvider.notifier).refreshSession();
      expect(await prefetched(), isTrue);
    });

    test('la coda è di chi l’ha fatta: chi entra dopo non la vede e non la invia', () async {
      store.useOwner('anna');
      await store.enqueue(tripId: 't-1', method: 'DELETE', path: '/api/trips/t-1/expenses/e-1', label: 'Di Anna');
      store.useOwner('bruno');
      await container.read(offlineSyncProvider.notifier).flush();
      expect(server.requests, isEmpty);
      expect(await store.pending(), isEmpty);
      await store.forget('bruno');
      expect(await store.waitingOf('anna'), 1);
      store.useOwner('anna');
      await container.read(offlineSyncProvider.notifier).flush();
      // Se era già in corso un invio (quello di Bruno), la coda di Anna parte subito dopo: si aspetta che sia vuota.
      for (var i = 0; i < 100 && (await store.pending()).isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(server.requests.where((r) => r.$1 == 'DELETE'), hasLength(1));
    });

    test('da offline le modifiche che servono i percorsi non si fanno e lo si dice', () async {
      await trips.get('t-1');
      server.online = false;

      await expectLater(trips.addStopFromPlace('t-1', 'd-1', 'p-1'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', startsWith('Sei offline: questa modifica richiede la connessione'))));
      expect(await store.pending(), isEmpty);
    });

    test('le risposte delle modifiche aggiornano il salvato; eliminare il viaggio lo toglie', () async {
      await trips.get('t-1');
      server.handle = (_) => (200, tripJson(version: 9));
      await trips.updateStop('t-1', 's-1', name: 'Colosseo', durationMinutes: 90);
      expect((await store.read(tripCacheKey('t-1')))!.data, containsPair('version', 9));

      server.handle = (_) => (204, null);
      await trips.delete('t-1');
      expect(await store.read(tripCacheKey('t-1')), isNull);
    });
  });
}
