import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_client.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_interceptor.dart';
import 'package:travel_planner/features/auth/data/auth_models.dart';
import 'package:travel_planner/main.dart';

import 'fake_server.dart';
import 'helpers.dart';

/// Server dell'autenticazione irraggiungibile.
class OfflineAuthRepository extends FakeAuthRepository {
  @override
  Future<AuthSession> refresh(String? refreshToken) async => throw ApiException('Impossibile contattare il server.');
}

ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(TravelPlannerApp)));

Future<void> goOffline(WidgetTester tester) async {
  containerOf(tester).read(connectivityProvider.notifier).reportOffline();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('senza rete all’avvio si entra con l’ultimo utente e i viaggi salvati', (tester) async {
    final offline = memoryOfflineStore();
    await inFakeTime(tester, () => offline.write('auth:user', adminUser.toJson()));
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), auth: OfflineAuthRepository(), offline: offline);

    expect(find.text('I tuoi viaggi'), findsOneWidget);
    expect(find.text('Roma in primavera'), findsOneWidget);
    await unmountApp(tester);
  });

  testWidgets('senza rete e senza un accesso precedente si resta al login', (tester) async {
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), auth: OfflineAuthRepository());

    expect(find.byKey(const Key('login-button')), findsOneWidget);
  });

  testWidgets('offline: barra in alto, ora dei dati salvati e modifiche in attesa', (tester) async {
    final offline = memoryOfflineStore();
    final today = DateTime.now();
    await inFakeTime(tester, () => offline.write(tripCacheKey('t-roma'), {'id': 't-roma'}, at: DateTime(today.year, today.month, today.day, 14, 32)));
    var reachable = false;
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), offline: offline, serverProbe: () async => reachable);
    expect(find.text('Disponibile offline'), findsOneWidget);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sei offline'), findsNothing);

    await goOffline(tester);
    await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'PUT', path: '/api/trips/t-roma/stops/s-1', body: {}, label: 'Modifica della tappa “Colosseo”'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sei offline. Stai usando i dati salvati sul dispositivo'), findsOneWidget);
    expect(find.text('1 modifica da inviare'), findsOneWidget);
    expect(find.byTooltip('Modifica della tappa “Colosseo”'), findsOneWidget);
    expect(find.text('Dati delle 14:32'), findsOneWidget);

    await tester.tap(find.text('Riprova'));
    await tester.pumpAndSettle();
    expect(find.text('Il server non è ancora raggiungibile.'), findsOneWidget);

    reachable = true;
    await tester.tap(find.text('Riprova'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sei offline'), findsNothing);
    expect(find.text('Dati delle 14:32'), findsNothing);
    await unmountApp(tester);
  });

  testWidgets('una modifica che il server non riesce a salvare si vede e si può scartare', (tester) async {
    final offline = memoryOfflineStore()..useOwner(adminUser.id);
    await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'DELETE', path: '/api/trips/t-roma/expenses/e-9', label: 'Eliminazione della spesa “Cena”'));
    final server = FakeServer()..handle = (o) => o.method == 'DELETE' ? (500, {'title': 'Errore del server.'}) : (200, tripJson());
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), offline: offline, overrides: [
      apiClientProvider.overrideWith((ref) => Dio(BaseOptions(baseUrl: 'http://api.test'))
        ..httpClientAdapter = server
        ..interceptors.add(OfflineInterceptor(ref))),
    ]);
    await tester.tap(find.byKey(const Key('pending-changes')));
    await tester.pumpAndSettle();
    expect(find.text('Eliminazione della spesa “Cena”'), findsOneWidget);
    expect(find.text('Errore del server.'), findsOneWidget);
    await tester.tap(find.byTooltip('Rinuncia'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Rinuncia'));
    await tester.pumpAndSettle();
    expect(find.text('È stato inviato tutto.'), findsOneWidget);
    expect(await inFakeTime(tester, offline.pending), isEmpty);
    await tester.tap(find.text('Ho capito'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pending-changes')), findsNothing);
  });

  testWidgets('al ritorno della rete le modifiche partono; quelle rifiutate si spiegano', (tester) async {
    final offline = memoryOfflineStore()..useOwner(adminUser.id);
    await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'PATCH', path: '/api/trips/t-roma/days/d-1', body: {'title': 'Roma barocca', 'startTime': '09:00'},
        label: 'Modifica di sabato 10 aprile'));
    await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'PUT', path: '/api/trips/t-roma/stops/s-2', body: {'name': 'Foro Romano', 'durationMinutes': 60},
        label: 'Modifica della tappa “Foro Romano”'));
    final server = FakeServer()
      ..handle = (o) => o.method == 'PUT'
          ? (409, {'title': 'Marco Rossi ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.'})
          : (200, tripJson());

    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), offline: offline, overrides: [
      apiClientProvider.overrideWith((ref) => Dio(BaseOptions(baseUrl: 'http://api.test'))
        ..httpClientAdapter = server
        ..interceptors.add(OfflineInterceptor(ref))),
    ]);

    expect(find.text('Una modifica fatta offline non è stata applicata'), findsOneWidget);
    expect(find.text('Un’altra è stata inviata.'), findsOneWidget);
    expect(find.text('Modifica della tappa “Foro Romano”'), findsOneWidget);
    expect(find.textContaining('Marco Rossi ha appena modificato'), findsOneWidget);
    expect(await inFakeTime(tester, offline.pending), isEmpty);
    await tester.tap(find.text('Ho capito'));
    await tester.pumpAndSettle();
    expect(find.text('1 modifica da inviare'), findsNothing);
  });

  testWidgets('uscire con modifiche non inviate chiede conferma e poi cancella i dati', (tester) async {
    final offline = memoryOfflineStore();
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), offline: offline);
    await goOffline(tester);
    await inFakeTime(tester, () => offline.enqueue(tripId: 't-roma', method: 'PUT', path: '/api/trips/t-roma/stops/s-1', body: {}, label: 'Modifica della tappa “Colosseo”'));
    await inFakeTime(tester, () => offline.write(tripCacheKey('t-roma'), {'id': 't-roma'}));
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Esci'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();
    expect(find.text('Uscire senza inviare le modifiche?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsWidgets);

    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Esci comunque'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-button')), findsOneWidget);
    expect(await inFakeTime(tester, offline.pending), isEmpty);
    expect(await inFakeTime(tester, () => offline.read(tripCacheKey('t-roma'))), isNull);
    await unmountApp(tester);
  });
}
