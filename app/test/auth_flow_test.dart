import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/admin/admin_users_screen.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/auth/data/auth_models.dart';
import 'package:travel_planner/features/auth/data/login_browser.dart';
import 'package:travel_planner/features/auth/data/login_verifier.dart';
import 'package:travel_planner/features/auth/presentation/login_screen.dart';
import 'package:travel_planner/features/trips/presentation/trips_screen.dart';

import 'fakes_maps.dart';
import 'helpers.dart';

void main() {
  testWidgets('senza sessione salvata mostra il login', (tester) async {
    await pumpApp(tester, size: mobileSize);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Accedi'), findsNWidgets(2));
  });

  testWidgets('con refresh token salvato riprende la sessione', (tester) async {
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'));

    expect(find.byType(TripsScreen), findsOneWidget);
  });

  testWidgets('API ferma al rinnovo della sessione: si resta dentro e i dati sul dispositivo restano', (tester) async {
    for (final status in [502, 503, 504, 429, 500]) {
      final offline = memoryOfflineStore();
      await inFakeTime(tester, () => offline.write('auth:user', adminUser.toJson()));
      final auth = FakeAuthRepository()..refreshError = ApiException('Il server non risponde', statusCode: status);
      final storage = FakeTokenStorage('refresh');
      await pumpApp(tester, size: desktopSize, auth: auth, storage: storage, offline: offline, serverProbe: () async => false);

      expect(find.byType(TripsScreen), findsOneWidget, reason: '$status');
      expect(storage.token, 'refresh', reason: '$status: il token resta per riprovare');
      // Coda, viaggi salvati e foto in coda: niente cancellato (clear() toglierebbe anche l'utente salvato).
      expect(await inFakeTime(tester, () => offline.read('auth:user')), isNotNull, reason: '$status');
    }
  });

  testWidgets('tempo reale: un token che sta per scadere si rinnova prima di ricollegarsi', (tester) async {
    // Il server chiude la connessione in tempo reale alla scadenza del token: ricollegarsi con quello vecchio fallirebbe.
    String jwt(Duration validity) {
      final exp = DateTime.now().add(validity).millisecondsSinceEpoch ~/ 1000;
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': 'u', 'exp': exp}))).replaceAll('=', '');
      return 'e30.$payload.firma';
    }

    final auth = FakeAuthRepository()..accessToken = jwt(const Duration(seconds: 20));
    await pumpApp(tester, size: desktopSize, auth: auth, storage: FakeTokenStorage('refresh'));
    final controller = ProviderScope.containerOf(tester.element(find.byType(TripsScreen))).read(authControllerProvider.notifier);
    final before = auth.refreshes;
    auth.accessToken = jwt(const Duration(minutes: 15));

    final token = await inFakeTime(tester, controller.freshAccessToken);

    expect(token, auth.accessToken);
    expect(auth.refreshes, before + 1);
    // Ancora valido a lungo: nessun rinnovo.
    await inFakeTime(tester, controller.freshAccessToken);
    expect(auth.refreshes, before + 1);
    expect(accessTokenExpiry('non-un-jwt'), isNull);
  });

  testWidgets('sessione non più valida (401): si esce e si dimenticano i dati salvati', (tester) async {
    final offline = memoryOfflineStore();
    await inFakeTime(tester, () => offline.write('auth:user', adminUser.toJson()));
    final auth = FakeAuthRepository()..refreshError = ApiException('Sessione non valida.', statusCode: 401);
    final storage = FakeTokenStorage('refresh');
    await pumpApp(tester, size: desktopSize, auth: auth, storage: storage, offline: offline);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(storage.token, isNull);
    expect(await inFakeTime(tester, () => offline.read('auth:user')), isNull);
  });

  ProviderContainer session(FakeAuthRepository auth, FakeTokenStorage storage, OfflineStore offline) {
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      tokenStorageProvider.overrideWithValue(storage),
      offlineStoreProvider.overrideWithValue(offline),
      offlineMapStoreProvider.overrideWithValue(MemoryOfflineMapStore()),
      loginBrowserProvider.overrideWithValue(FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_code=424242'))),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  test('sessione scaduta con modifiche in coda: restano, e ripartono solo per la stessa persona', () async {
    final offline = memoryOfflineStore();
    final storage = FakeTokenStorage('refresh');
    final auth = FakeAuthRepository();
    var container = session(auth, storage, offline);
    container.read(authControllerProvider);
    await pumpEventQueue();
    expect(container.read(authControllerProvider), isA<Authenticated>());
    await offline.write('/api/trips/t-1', {'id': 't-1'});
    await offline.enqueue(tripId: 't-1', method: 'DELETE', path: '/api/trips/t-1/expenses/e-1', label: 'Spesa');
    await offline.enqueueUpload(tripId: 't-1', fileName: 'scontrino.jpg', bytes: [1]);

    auth.refreshError = ApiException('Sessione non valida.', statusCode: 401);
    await container.read(authControllerProvider.notifier).refreshSession();
    final out = container.read(authControllerProvider) as Unauthenticated;
    expect((out.expired, out.waiting), (true, 2));
    expect(await offline.read('/api/trips/t-1'), isNull, reason: 'i viaggi non si leggono più');

    // Entra un'altra persona: non vede niente, e uscendo non cancella la coda della prima.
    container = session(FakeAuthRepository(user: plainUser), storage, offline);
    container.read(authControllerProvider);
    await pumpEventQueue();
    await container.read(authControllerProvider.notifier).signIn();
    expect((container.read(authControllerProvider) as Authenticated).user.id, plainUser.id);
    expect(await offline.pending(), isEmpty);
    await container.read(authControllerProvider.notifier).logout();
    expect(await offline.waitingOf(adminUser.id), 2);

    // Rientra la prima: ritrova tutto.
    container = session(FakeAuthRepository(), storage, offline);
    container.read(authControllerProvider);
    await pumpEventQueue();
    await container.read(authControllerProvider.notifier).signIn();
    expect(await offline.pending(), hasLength(1));
    expect(await offline.pendingUploads(), hasLength(1));
  });

  test('uscita durante un rinnovo: nessuno torna dentro e la sessione nuova si chiude', () async {
    final offline = memoryOfflineStore();
    final storage = FakeTokenStorage('refresh');
    final auth = _SlowAuth();
    final container = session(auth, storage, offline);
    final controller = container.read(authControllerProvider.notifier);
    auth.gate.complete();
    await pumpEventQueue();
    expect(container.read(authControllerProvider), isA<Authenticated>());

    auth.gate = Completer();
    final running = controller.refreshSession();
    await pumpEventQueue();
    await controller.logout();
    auth.gate.complete();
    expect(await running, isFalse);
    expect(container.read(authControllerProvider), isA<Unauthenticated>());
    expect(storage.token, isNull);
    expect(auth.closed, hasLength(2), reason: 'la sessione di prima e quella appena rinnovata');
  });

  testWidgets('accesso con Authelia: si apre il browser e al ritorno si entra', (tester) async {
    final auth = FakeAuthRepository();
    final storage = FakeTokenStorage();
    final browser = FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_code=424242'));
    await pumpApp(tester, size: mobileSize, auth: auth, storage: storage, loginBrowser: browser);

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(browser.opened.single.path, '/api/auth/oidc/start');
    // Il verificatore resta nell'app: all'avvio va solo la sua challenge, allo scambio il verificatore.
    final challenge = browser.opened.single.queryParameters['challenge'];
    expect(challenge, hasLength(43));
    expect(auth.challenge, challenge);
    expect(auth.exchangedCodes, ['424242']);
    expect(browser.verifier, isNull);
    expect(find.byType(TripsScreen), findsOneWidget);
    expect(storage.token, 'refresh');
  });

  test('challenge del verificatore come PKCE S256 (esempio di RFC 7636)', () {
    expect(loginChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'), 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
    final verifier = newLoginVerifier();
    expect(verifier, hasLength(43));
    expect(verifier, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
    expect(newLoginVerifier(), isNot(verifier));
  });

  testWidgets('pagina di accesso chiusa: si resta sul login senza errori', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, size: mobileSize, auth: auth, loginBrowser: FakeLoginBrowser());

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byKey(const Key('login-error')), findsNothing);
    expect(auth.exchangedCodes, isEmpty);
  });

  testWidgets('account senza il gruppo: messaggio chiaro', (tester) async {
    final browser = FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_error=unauthorized'));
    await pumpApp(tester, size: mobileSize, loginBrowser: browser);

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.textContaining('non è abilitato a Travel Planner'), findsOneWidget);
  });

  testWidgets('codice scaduto allo scambio: si chiede di riprovare', (tester) async {
    final browser = FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_code=vecchio'));
    await pumpApp(tester, size: mobileSize, loginBrowser: browser);

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.text("L'accesso è scaduto. Riprova."), findsOneWidget);
  });

  testWidgets("web: il ritorno da Authelia nell'indirizzo completa l'accesso all'avvio", (tester) async {
    final auth = FakeAuthRepository();
    // Verificatore rimasto in sessionStorage dall'avvio dell'accesso in questa scheda.
    final browser = FakeLoginBrowser(pending: Uri.parse('https://viaggi.example/?login_code=424242'), verifier: 'verificatore');
    await pumpApp(tester, size: desktopSize, auth: auth, loginBrowser: browser);

    expect(auth.exchangedCodes, ['424242']);
    expect(browser.opened, isEmpty);
    expect(browser.verifier, isNull);
    expect(find.byType(TripsScreen), findsOneWidget);
  });

  testWidgets("web: un codice già usato rimasto nell'indirizzo non fa uscire chi ha ancora la sessione", (tester) async {
    // C-370: ricaricando la pagina dopo l'accesso il codice veniva riscambiato e si finiva sul login. Ora il
    // verificatore è già stato usato: il codice non si riscambia nemmeno.
    final auth = FakeAuthRepository();
    final browser = FakeLoginBrowser(pending: Uri.parse('https://viaggi.example/?login_code=usato#/trips'));
    await pumpApp(tester, size: desktopSize, auth: auth, storage: FakeTokenStorage('refresh'), loginBrowser: browser);

    expect(auth.exchangedCodes, isEmpty);
    expect(find.byType(TripsScreen), findsOneWidget);
  });

  testWidgets("web: link con il codice di un altro (login CSRF), non si entra nel suo account", (tester) async {
    // L'attaccante entra come sé stesso, si ferma al ritorno da Authelia e manda alla vittima il link con il suo
    // codice, valido: senza un accesso avviato in questa scheda non c'è verificatore e il codice non si scambia.
    final auth = FakeAuthRepository(validCode: 'codice-attaccante');
    final browser = FakeLoginBrowser(pending: Uri.parse('https://viaggi.example/?login_code=codice-attaccante'));
    await pumpApp(tester, size: desktopSize, auth: auth, loginBrowser: browser);

    expect(auth.exchangedCodes, isEmpty);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text("L'accesso è scaduto. Riprova."), findsOneWidget);
  });

  testWidgets('web: codice già usato e nessuna sessione, si chiede di riprovare', (tester) async {
    final browser = FakeLoginBrowser(pending: Uri.parse('https://viaggi.example/?login_code=usato'));
    await pumpApp(tester, size: desktopSize, loginBrowser: browser);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text("L'accesso è scaduto. Riprova."), findsOneWidget);
  });

  test("web: dall'indirizzo si tolgono solo i parametri del ritorno da Authelia", () {
    String clean(String url) => withoutLoginReturn(Uri.parse(url)).toString();

    expect(clean('http://localhost:5300/?login_code=abc'), 'http://localhost:5300/');
    expect(clean('http://localhost:5300/?login_code=abc#/trips'), 'http://localhost:5300/#/trips');
    expect(clean('https://viaggi.example/app/?lang=en&login_error=disabled#/login'), 'https://viaggi.example/app/?lang=en#/login');
    expect(clean('https://viaggi.example/#/trips/t-1'), 'https://viaggi.example/#/trips/t-1');
  });

  testWidgets('web: errore nel ritorno mostrato sulla pagina di accesso', (tester) async {
    final browser = FakeLoginBrowser(pending: Uri.parse('https://viaggi.example/?login_error=disabled'));
    await pumpApp(tester, size: desktopSize, loginBrowser: browser);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text("Il tuo account è stato bloccato dall'amministratore."), findsOneWidget);
  });

  testWidgets("l'utente non amministratore non vede la gestione utenti", (tester) async {
    await pumpApp(tester, size: desktopSize, auth: FakeAuthRepository(user: plainUser), storage: FakeTokenStorage('refresh'));

    expect(find.text('Utenti'), findsNothing);
    expect(find.text('Account'), findsOneWidget);
  });

  testWidgets("l'amministratore vede gli account, il link agli utenti e blocca qualcuno", (tester) async {
    final users = FakeAdminUsersRepository();
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), adminUsers: users);

    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminUsersScreen), findsOneWidget);
    expect(find.text('Gestisci utenti'), findsOneWidget);
    expect(find.textContaining('«travel-planner»'), findsOneWidget);
    expect(find.text('Aggiungi utente'), findsNothing);

    // Il proprio interruttore è disattivato; quello di Marco blocca l'account.
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(users.users.firstWhere((u) => u.id == 'u-2').isActive, isFalse);
  });

  testWidgets('logout riporta al login e cancella il token', (tester) async {
    final storage = FakeTokenStorage('refresh');
    await pumpApp(tester, size: mobileSize, storage: storage);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    // Con le liste modello la pagina Account supera l'altezza del telefono.
    await tester.ensureVisible(find.text('Esci'));
    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(storage.token, isNull);
  });
}

/// Rinnovo che risponde solo quando lo decide il test.
class _SlowAuth extends FakeAuthRepository {
  var gate = Completer<void>();
  final closed = <String?>[];

  @override
  Future<AuthSession> refresh(String? refreshToken) async {
    await gate.future;
    return super.refresh(refreshToken);
  }

  @override
  Future<void> logout(String? refreshToken) async => closed.add(refreshToken);
}
