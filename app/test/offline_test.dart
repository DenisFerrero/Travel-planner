import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/core/api/api_client.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/core/offline/offline_interceptor.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/trips/application/offline_sync.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';

import 'fake_server.dart';
import 'helpers.dart';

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
