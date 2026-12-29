
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:travel_planner/features/home/home_place.dart';
import 'package:travel_planner/features/home/travel_documents.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/application/unread_notifications.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/notifications/presentation/notifications_screen.dart';
import 'package:travel_planner/core/theme/app_theme.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/map/offline_maps.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_files.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/core/widgets/language.dart';
import 'package:travel_planner/features/trips/presentation/map_background.dart';
import 'package:travel_planner/features/admin/admin_users_repository.dart';
import 'package:travel_planner/features/admin/system_status_repository.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/auth/data/auth_models.dart';
import 'package:travel_planner/features/auth/data/auth_repository.dart';
import 'package:travel_planner/features/auth/data/login_browser.dart';
import 'package:travel_planner/features/auth/data/login_verifier.dart';
import 'package:travel_planner/features/auth/data/token_storage.dart';
import 'package:travel_planner/features/home/account_data_repository.dart';
import 'package:travel_planner/features/home/calendar_feed_repository.dart';
import 'package:travel_planner/features/places/data/places_repository.dart';
import 'package:travel_planner/features/trips/data/checklist_templates.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart' show ChecklistKind;
import 'package:travel_planner/features/trips/data/trip_realtime.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';
import 'package:travel_planner/main.dart';

import 'fakes_maps.dart';
import 'fakes_notifications.dart';
import 'fakes_status.dart';
import 'fake_realtime.dart';
import 'fakes_trips.dart';

const desktopSize = Size(1440, 900);

/// Desktop più alto, per i test che contano tutti gli elementi di un elenco costruito solo dove si vede.
const tallDesktopSize = Size(1440, 1200);
const mobileSize = Size(390, 844);

const adminUser = AppUser(id: 'u-admin', email: 'giulia@example.com', displayName: 'Giulia Bianchi', locale: 'it', role: 'Admin');
const plainUser = AppUser(id: 'u-plain', email: 'marco@example.com', displayName: 'Marco Rossi', locale: 'it', role: 'User');

/// Carica i font veri (Overpass e icone Material): senza, i test disegnano rettangoli al posto del testo.
Future<void> loadAppFonts() async {
  final overpass = FontLoader('Overpass');
  for (final weight in ['Regular', 'SemiBold', 'ExtraBold']) {
    overpass.addFont(rootBundle.load('assets/fonts/Overpass-$weight.ttf'));
  }
  await overpass.load();

  // Il font delle icone è già tra le risorse dei test (uses-material-design): non dipende da dove sta l'SDK.
  final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

class FakeTokenStorage implements TokenStorage {
  FakeTokenStorage([this.token]);

  String? token;

  @override
  Future<String?> readRefreshToken() async => token;

  @override
  Future<void> writeRefreshToken(String? value) async => token = value;
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.user = adminUser, this.validCode = '424242'});

  final AppUser user;

  /// Codice monouso che il server accetta nello scambio.
  final String validCode;
  final exchangedCodes = <String>[];

  /// Errore del rinnovo della sessione (es. API ferma dietro il proxy), null = rinnovo riuscito.
  ApiException? refreshError;

  /// Access token delle sessioni emesse e quante volte la sessione è stata rinnovata.
  String accessToken = 'access';
  var refreshes = 0;

  AuthSession get _session => AuthSession(accessToken: accessToken, refreshToken: 'refresh', user: user);

  /// Challenge dell'ultimo accesso avviato: come il server, lo scambio vuole il suo verificatore.
  String? challenge;

  @override
  Uri loginUrl({String? returnUrl, required String challenge}) {
    this.challenge = challenge;
    return Uri.parse('https://viaggi.example/api/auth/oidc/start')
        .replace(queryParameters: {'target': 'android', 'returnUrl': ?returnUrl, 'challenge': challenge});
  }

  @override
  Future<AuthSession> exchange(String code, String verifier) async {
    exchangedCodes.add(code);
    if (code != validCode || (challenge != null && loginChallenge(verifier) != challenge)) {
      throw ApiException('Accesso non valido o scaduto. Riprova.', statusCode: 401);
    }
    return _session;
  }

  @override
  Future<AuthSession> refresh(String? refreshToken) async {
    refreshes++;
    if (refreshToken == null) throw ApiException('Sessione non valida.', statusCode: 401);
    if (refreshError case final error?) throw error;
    return _session;
  }

  @override
  Future<void> logout(String? refreshToken) async {}
}

/// Pagina di Authelia finta: restituisce l'indirizzo di ritorno scelto dal test (null = pagina chiusa).
class FakeLoginBrowser implements LoginBrowser {
  FakeLoginBrowser({this.back, this.pending, this.verifier});

  /// Verificatore dell'accesso avviato da questa scheda (sul web, rimasto in sessionStorage prima di Authelia).
  String? verifier;

  @override
  void rememberVerifier(String value) => verifier = value;

  @override
  String? takeVerifier() {
    final value = verifier;
    verifier = null;
    return value;
  }

  /// Ritorno all'app dopo [open], es. `travelplanner://auth?login_code=424242`.
  Uri? back;

  /// Ritorno già nell'indirizzo della pagina all'avvio (web).
  Uri? pending;
  final opened = <Uri>[];

  @override
  String? get returnUrl => null;

  @override
  Future<Uri?> open(Uri url) async {
    opened.add(url);
    return back;
  }

  @override
  Uri? takePendingReturn() {
    final value = pending;
    pending = null;
    return value;
  }
}

class FakeAdminUsersRepository implements AdminUsersRepository {
  final users = <AdminUser>[
    AdminUser(id: 'u-admin', email: 'giulia@example.com', displayName: 'Giulia Bianchi', isAdmin: true, isActive: true, lastLoginAt: DateTime(2026, 11, 28, 21, 40)),
    AdminUser(id: 'u-2', email: 'marco.rossi@example.com', displayName: 'Marco Rossi', isAdmin: false, isActive: true, lastLoginAt: DateTime(2026, 11, 27, 9, 5)),
    const AdminUser(id: 'u-3', email: 'anna.verdi@example.com', displayName: 'Anna Verdi', isAdmin: false, isActive: true),
    AdminUser(id: 'u-4', email: 'luca.neri@example.com', displayName: 'Luca Neri', isAdmin: false, isActive: false, lastLoginAt: DateTime(2026, 10, 2, 18, 30)),
  ];

  @override
  Future<AdminUsersPage> list() async => AdminUsersPage(users: List.of(users), manageUrl: 'https://utenti.example');

  @override
  Future<AdminUser> setActive(String id, bool isActive) async {
    final index = users.indexWhere((u) => u.id == id);
    final u = users[index];
    users[index] = AdminUser(id: u.id, email: u.email, displayName: u.displayName, isAdmin: u.isAdmin, isActive: isActive, lastLoginAt: u.lastLoginAt);
    return users[index];
  }
}

/// Esportazione ed eliminazione dell'account in memoria: [sample] è l'anteprima di tutti gli account, [deleted] le
/// eliminazioni ricevute (id dell'account, o "me").
class FakeAccountDataRepository implements AccountDataRepository {
  FakeAccountDataRepository({AccountDeletionPreview? preview}) : sample = preview ?? samplePreview;

  static const samplePreview = AccountDeletionPreview(
    displayName: 'Giulia Bianchi',
    email: 'giulia@example.com',
    tripsToDelete: [DeletionTrip(id: 't-solo', name: 'Weekend a Torino')],
    tripsToHandOver: [
      HandOverTrip(
        id: 't-roma',
        name: 'Roma in primavera',
        candidates: [HandOverCandidate(userId: 'u-2', displayName: 'Marco Rossi'), HandOverCandidate(userId: 'u-3', displayName: 'Anna Verdi')],
        suggestedOwnerId: 'u-2',
      ),
    ],
    tripsToLeave: [DeletionTrip(id: 't-lisbona', name: 'Lisbona')],
    openBalances: [OpenBalance(tripName: 'Roma in primavera', balanceCents: 4320, currency: 'EUR')],
    sharedPhotos: 12,
    photosEnabled: true,
    places: 7,
    manageUrl: 'https://utenti.example',
  );

  final AccountDeletionPreview sample;
  final deleted = <({String user, String confirmation, Map<String, String> newOwners, bool deletePhotos})>[];
  final exports = <String>[];

  @override
  Future<Uri> exportLink() async {
    exports.add('link');
    return Uri.parse('https://viaggi.example/api/me/export/u-admin?expires=1&signature=firma');
  }

  @override
  Future<AccountDeletionPreview> preview({String? userId}) async => sample;

  @override
  Future<void> delete({String? userId, required String confirmation, required Map<String, String> newOwners, required bool deletePhotos}) async =>
      deleted.add((user: userId ?? 'me', confirmation: confirmation, newOwners: Map.of(newOwners), deletePhotos: deletePhotos));
}

/// Liste modello in memoria; con [sample] due liste, "Montagna" e "Weekend in città".
class FakeChecklistTemplatesRepository implements ChecklistTemplatesRepository {
  FakeChecklistTemplatesRepository({bool sample = false}) {
    if (sample) {
      templates.addAll([
        const ChecklistTemplate(id: 'tpl-1', name: 'Montagna', items: [
          ChecklistTemplateItem(kind: ChecklistKind.todo, text: 'Prenotare il rifugio', dueDaysBefore: 30),
          ChecklistTemplateItem(kind: ChecklistKind.packing, text: 'Scarponi', notes: 'Già impermeabilizzati'),
          ChecklistTemplateItem(kind: ChecklistKind.packing, text: 'Documento d’identità', perPerson: true),
        ]),
        const ChecklistTemplate(id: 'tpl-2', name: 'Weekend in città', items: [
          ChecklistTemplateItem(kind: ChecklistKind.packing, text: 'Scarpe comode'),
          ChecklistTemplateItem(kind: ChecklistKind.packing, text: 'Caricabatterie portatile'),
        ]),
      ]);
    }
  }

  final templates = <ChecklistTemplate>[];
  final calls = <String>[];
  var _next = 1;

  void _sort() => templates.sort((a, b) => a.name.compareTo(b.name));

  void _checkName(String name, String? exceptId) {
    if (templates.any((t) => t.name.toLowerCase() == name.trim().toLowerCase() && t.id != exceptId)) {
      throw ApiException('Hai già una lista modello con questo nome.', statusCode: 409);
    }
  }

  @override
  Future<List<ChecklistTemplate>> list() async => [...templates];

  @override
  Future<ChecklistTemplate> create(String name, List<ChecklistTemplateItem> items) async {
    calls.add('create $name');
    _checkName(name, null);
    final template = ChecklistTemplate(id: 'tpl-new-${_next++}', name: name.trim(), items: items);
    templates.add(template);
    _sort();
    return template;
  }

  @override
  Future<ChecklistTemplate> update(String id, String name, List<ChecklistTemplateItem> items) async {
    calls.add('update $name');
    _checkName(name, id);
    final template = ChecklistTemplate(id: id, name: name.trim(), items: items);
    templates[templates.indexWhere((t) => t.id == id)] = template;
    _sort();
    return template;
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete $id');
    templates.removeWhere((t) => t.id == id);
  }
}

/// Calendario in abbonamento in memoria: ogni nuovo link ha un numero diverso, come una chiave nuova.
class FakeCalendarFeedRepository implements CalendarFeedRepository {
  FakeCalendarFeedRepository({bool existing = false}) : _version = existing ? 1 : 0, _enabled = existing;

  int _version;
  bool _enabled;
  final calls = <String>[];

  Uri? get _url => _enabled ? Uri.parse('https://viaggi.example/api/calendar/u-plain/chiave$_version.ics') : null;

  @override
  Future<Uri?> get() async => _url;

  @override
  Future<Uri?> create() async {
    calls.add('create');
    _version++;
    _enabled = true;
    return _url;
  }

  @override
  Future<void> revoke() async {
    calls.add('revoke');
    _version++;
    _enabled = false;
  }
}

/// Archivio offline in memoria, nuovo per ogni test.
OfflineStore memoryOfflineStore({OfflineFiles? files}) {
  final factory = newDatabaseFactoryMemory();
  Future<Database> open() => factory.openDatabase('offline.db');
  return files == null ? OfflineStore(open) : OfflineStore(open, files: files);
}

/// Esegue un'operazione sull'archivio offline dentro il tempo finto del test, facendolo avanzare finché finisce
/// (l'archivio usa dei timer: con `runAsync` resterebbe legato al tempo reale e l'app non lo vedrebbe finire).
Future<T> inFakeTime<T>(WidgetTester tester, Future<T> Function() operation) async {
  var done = false;
  late T result;
  Object? error;
  operation().then((value) {
    result = value;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  for (var i = 0; !done && i < 500; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  if (error != null) throw error!;
  if (!done) throw StateError('Operazione sull’archivio offline non terminata');
  return result;
}

/// Avvia l'app completa con dimensione schermo e dipendenze finte.
Future<void> pumpApp(
  WidgetTester tester, {
  required Size size,
  FakeAuthRepository? auth,
  FakeTokenStorage? storage,
  FakeLoginBrowser? loginBrowser,
  FakeAdminUsersRepository? adminUsers,
  FakeSystemStatusRepository? systemStatus,
  FakeCalendarFeedRepository? calendarFeed,
  FakeAccountDataRepository? accountData,
  FakeChecklistTemplatesRepository? templates,
  FakeHomeRepository? home,
  FakeTripsRepository? trips,
  FakePlacesRepository? places,
  FakeTripRealtime? realtime,
  FakeNotificationsRepository? notifications,
  OfflineStore? offline,
  OfflineMapStore? maps,
  Future<bool> Function()? serverProbe,
  List<Override> overrides = const [],
  Locale locale = const Locale('it'),
  List<String>? savedLanguages,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  // I test cercano i testi in italiano: dispositivo in italiano salvo diversa indicazione.
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  // Tema del dispositivo (l'app segue il dispositivo salvo scelta diversa); i colori globali tornano chiari dopo.
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(() => AppColors.applyBrightness(Brightness.light));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
      tokenStorageProvider.overrideWithValue(storage ?? FakeTokenStorage()),
      loginBrowserProvider.overrideWithValue(loginBrowser ?? FakeLoginBrowser()),
      adminUsersRepositoryProvider.overrideWithValue(adminUsers ?? FakeAdminUsersRepository()),
      systemStatusRepositoryProvider.overrideWithValue(systemStatus ?? FakeSystemStatusRepository()),
      calendarFeedRepositoryProvider.overrideWithValue(calendarFeed ?? FakeCalendarFeedRepository()),
      accountDataRepositoryProvider.overrideWithValue(accountData ?? FakeAccountDataRepository()),
      checklistTemplatesRepositoryProvider.overrideWithValue(templates ?? FakeChecklistTemplatesRepository()),
      tripsRepositoryProvider.overrideWithValue(trips ?? FakeTripsRepository()),
      homeRepositoryProvider.overrideWithValue(home ?? FakeHomeRepository()),
      placesRepositoryProvider.overrideWithValue(places ?? FakePlacesRepository()),
      tripRealtimeProvider.overrideWithValue(realtime ?? FakeTripRealtime()),
      notificationsRepositoryProvider.overrideWithValue(notifications ?? FakeNotificationsRepository()),
      notificationsPollIntervalProvider.overrideWithValue(null),
      deviceNotificationsTimersProvider.overrideWithValue(false),
      notificationsClockProvider.overrideWithValue(() => notificationsNow),
      offlineStoreProvider.overrideWithValue(offline ?? memoryOfflineStore()),
      offlineMapStoreProvider.overrideWithValue(maps ?? MemoryOfflineMapStore()),
      serverProbeProvider.overrideWithValue(serverProbe ?? () async => true),
      profileLanguageSaverProvider.overrideWithValue((language) async => savedLanguages?.add(language)),
      ...overrides,
      // Niente tile dalla rete nei test: la mappa mostra solo tappe e percorsi.
      rasterTilesProvider.overrideWithValue(null),
    ],
    child: const TravelPlannerApp(),
  ));
  await tester.pumpAndSettle();
}

/// Smonta l'app per annullare timer ancora attivi.
Future<void> unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

/// Pulsante di una sezione del viaggio: su mobile è un'icona con il nome come suggerimento, altrimenti un'etichetta
/// (eventualmente con un numero, es. "Proposte (2)").
FinderBase<Element> findSection(String label) {
  if (find.byTooltip(label).evaluate().isNotEmpty) return find.byTooltip(label);
  if (find.text(label).evaluate().isNotEmpty) return find.text(label);
  return find.textContaining(RegExp('^${RegExp.escape(label)}' r' \(\d+\)$'));
}

/// Primo elenco che scorre in verticale: sul telefono la barra delle sezioni del viaggio scorre in orizzontale.
FinderBase<Element> get verticalScrollable =>
    find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).first;

/// Casa della persona sul server finto (nessuna, salvo indicazione).
class FakeHomeRepository implements HomeRepository {
  FakeHomeRepository([this.home]);

  HomePlace? home;

  @override
  Future<HomePlace?> load() async => home;

  @override
  Future<HomePlace?> save({required String name, required double latitude, required double longitude, String? address}) async =>
      home = HomePlace(name: name, latitude: latitude, longitude: longitude, address: address);

  @override
  Future<void> clear() async => home = null;

  List<TravelDocument> documents = [];

  @override
  Future<List<TravelDocument>> loadDocuments() async => documents;

  @override
  Future<List<TravelDocument>> saveDocuments(List<TravelDocument> documents) async => this.documents = [...documents];
}
