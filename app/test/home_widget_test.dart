import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/home_widget/home_widget_controller.dart';
import 'package:travel_planner/features/home_widget/home_widget_data.dart';
import 'package:travel_planner/features/home_widget/home_widget_store.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';

import 'device_notifications_test.dart' show FakeBackgroundSession, FakeScheduler;
import 'fakes_trips.dart';
import 'helpers.dart';
import 'journey_day_test.dart' show tripDayOfTravel;

/// Il widget sul telefono, finto: conta i ridisegni e fa finta di essere stato toccato.
class FakeHomeWidgetPlatform implements HomeWidgetPlatform {
  FakeHomeWidgetPlatform({this.widgets = 1, this.tapped});

  int widgets;
  String? tapped;
  var refreshes = 0;
  void Function(String route)? handler;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<int> installed() async => widgets;

  @override
  Future<String?> launchRoute() async {
    final route = tapped;
    tapped = null;
    return route;
  }

  @override
  void onOpen(void Function(String route) handler) => this.handler = handler;
}

/// Ora di Roma (UTC+2 in aprile) del 10 aprile 2027, la prima giornata del viaggio d'esempio.
DateTime _rome(int hour, int minute, {int day = 10}) => DateTime.utc(2027, 4, day, hour - 2, minute);

Future<HomeWidgetEntry> _entryAt(FakeTripsRepository trips, DateTime now) async =>
    (await writeHomeWidget(trips, MemoryHomeWidgetStore(), now)).entryAt(now);

void main() {
  group('dati del widget', () {
    test('viaggio in corso: dove si è, la prossima tappa e quando partire', () async {
      final trips = FakeTripsRepository();
      final snapshot = await writeHomeWidget(trips, MemoryHomeWidgetStore(), _rome(8, 0));

      final atColosseum = snapshot.entryAt(_rome(9, 30));
      expect(atColosseum.caption, 'Roma in primavera, Roma antica');
      expect((atColosseum.title, atColosseum.detail, atColosseum.time, atColosseum.timeLabel), ('Colosseo', 'Poi Fori Imperiali', '10:30', 'partenza'));
      expect(atColosseum.route, '/trips/t-roma');

      // Verso la trattoria, a orario fisso alle 13:00: si parte alle 12:46.
      final toLunch = snapshot.entryAt(_rome(11, 50));
      expect((toLunch.title, toLunch.detail, toLunch.time, toLunch.accent), ('Trattoria da Enzo', '14 min a piedi, arrivo alle 13:00', '12:46', true));
      // Partiti: conta l'ora d'arrivo.
      final walking = snapshot.entryAt(_rome(12, 50));
      expect((walking.time, walking.timeLabel, walking.accent), ('13:00', 'arrivo', false));

      expect(snapshot.entryAt(_rome(16, 0)).title, 'Tappe di oggi finite');
      // A mezzanotte la giornata dopo, con la sua prima tappa.
      expect(snapshot.entryAt(_rome(7, 0, day: 11)).title, 'Musei Vaticani');
    });

    test('con due viaggi in corso vince quello con tappe, non la giornata libera', () async {
      final trips = FakeTripsRepository();
      final roma = await trips.get('t-roma');
      // Un viaggio iniziato prima, con oggi una giornata senza tappe: in testa all'elenco ma senza niente da fare.
      final free = Trip(
        id: 't-libero',
        name: 'Weekend lungo',
        startDate: DateTime(2027, 4, 9),
        endDate: DateTime(2027, 4, 10),
        timeZone: 'Europe/Rome',
        currency: 'EUR',
        role: TripRole.owner,
        version: 1,
        members: const [],
        days: [TripDay(id: 'd-libero', date: DateTime(2027, 4, 10), startTime: '09:00', stops: const [])],
      );
      final entry = homeWidgetEntryAt(await trips.list(), [free, roma], _rome(9, 30));
      expect((entry.caption, entry.title), ('Roma in primavera, Roma antica', 'Colosseo'));
      // Senza tappe da nessuna parte resta la giornata libera del primo.
      expect(homeWidgetEntryAt(const [], [free], _rome(9, 30)).caption, 'Weekend lungo');
    });

    test('le voci cambiano solo quando cambia qualcosa e il widget sceglie quella del momento', () async {
      final snapshot = await writeHomeWidget(FakeTripsRepository(), MemoryHomeWidgetStore(), _rome(8, 0));
      for (final (a, b) in [for (var i = 1; i < snapshot.entries.length; i++) (snapshot.entries[i - 1], snapshot.entries[i])]) {
        expect(a.sameContent(b), isFalse);
        expect(a.from.isBefore(b.from), isTrue);
      }
      // Prima della prima voce vale la prima; i dati scadono dopo una settimana.
      expect(snapshot.entryAt(_rome(7, 0)), snapshot.entries.first);
      final json = jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, dynamic>;
      expect(json['expiresAt'], _rome(8, 0).add(homeWidgetHorizon).millisecondsSinceEpoch);
      final again = HomeWidgetEntry.fromJson((json['entries'] as List).first as Map<String, dynamic>);
      expect(again.sameContent(snapshot.entries.first), isTrue);
      expect(again.from, snapshot.entries.first.from);
    });

    test('il ritardo del gruppo sposta gli orari', () async {
      final trips = FakeTripsRepository();
      final before = await _entryAt(trips, _rome(11, 50));
      await trips.setDelay('t-roma', 'd-1', fromStopId: 's-2', minutes: 30);
      final after = await _entryAt(trips, _rome(11, 50));
      expect(before.title, 'Trattoria da Enzo');
      // Mezz'ora dopo si è ancora ai Fori, che ora finiscono alle 12:11.
      expect((after.title, after.detail), ('Fori Imperiali', 'Poi Trattoria da Enzo'));
    });

    test('spostamento: quando essere in aeroporto, poi l’arrivo nell’ora del luogo', () async {
      final trips = FakeTripsRepository(withJourneys: true);
      final morning = await _entryAt(trips, _rome(8, 0, day: 12));
      // Il gruppo si ritrova al volo: l'ora in cui essere in aeroporto.
      expect(morning.title, 'Roma Fiumicino – Lisbona Humberto Delgado');
      expect((morning.detail, morning.time, morning.timeLabel, morning.accent), ('Essere lì entro le 16:00', '18:00', 'parte', true));

      // In volo il passo in corso, con l'arrivo nell'ora del luogo e lo spostamento sopra.
      final flying = await _entryAt(trips, _rome(19, 0, day: 12));
      expect((flying.caption, flying.title, flying.detail), ('Roma Fiumicino – Lisbona Humberto Delgado', 'Volo TP 841', 'Roma Fiumicino – Lisbona Humberto Delgado'));
      expect((flying.time, flying.timeLabel), ('19:35', 'arrivo'));
      // Le 19:35 di Lisbona sono le 20:35 di Roma.
      expect((await _entryAt(trips, _rome(20, 40, day: 12))).title, 'Giornata libera');
    });

    test('spostamento con i propri passi: chi parte prima del ritrovo vede la sua uscita e il passo in corso', () async {
      final trips = tripDayOfTravel();
      final journey = (await trips.get('t-roma')).journey('j-day')!;
      final mine = journey.personOf('u-admin')!, car = journey.leg('jl-car')!;
      Future<HomeWidgetEntry> at(DateTime now, String? me) async => (await writeHomeWidget(trips, MemoryHomeWidgetStore(), now, me: me)).entryAt(now);

      // In auto verso il parcheggio prima del ritrovo: l'uscita è la propria, non quella del gruppo.
      final morning = await at(_rome(8, 0, day: 12), 'u-admin');
      expect((morning.time, morning.timeLabel), (mine.departure.time, 'parte'));
      expect(mine.departure.at.isBefore(journey.departure!.at), isTrue);
      expect((await at(_rome(8, 0, day: 12), null)).time, journey.departure!.time);

      // Durante l'auto il passo in corso è l'auto, per chi la guida; chi va in taxi non la vede.
      final driving = car.departure!.at.add(const Duration(minutes: 5));
      final entry = await at(driving, 'u-admin');
      expect((entry.title, entry.time, entry.timeLabel), (car.title, car.arrival!.time, 'arrivo'));
      expect((await at(driving, 'u-2')).title, isNot(car.title));
    });

    test('nessun viaggio oggi: il prossimo, con i giorni che mancano', () async {
      final trips = FakeTripsRepository();
      final later = await _entryAt(trips, DateTime(2027, 3, 30, 12));
      expect((later.caption, later.title, later.detail), ('Prossimo viaggio', 'Roma in primavera', 'tra 11 giorni, 10–12 aprile 2027'));
      expect((await _entryAt(trips, DateTime(2027, 4, 9, 12))).detail, startsWith('domani'));
      // Finito il viaggio di Roma, tocca a Lisbona.
      expect((await _entryAt(trips, DateTime(2027, 4, 20, 12))).title, 'Lisbona con gli amici');
    });

    test('nessun viaggio e fuori dall’account', () async {
      final none = await _entryAt(FakeTripsRepository(empty: true), DateTime(2027, 4, 1, 12));
      expect((none.title, none.route), ('Nessun viaggio in programma', '/trips'));
      expect(HomeWidgetSnapshot.signedOut(DateTime(2027, 4, 1)).entries.single.title, 'Accedi per vedere i tuoi viaggi');
    });

    test('testi nella lingua dell’app', () async {
      applyLocale(const Locale('en'));
      addTearDown(() => applyLocale(const Locale('it')));
      final trips = FakeTripsRepository();
      final next = await _entryAt(trips, DateTime(2027, 3, 30, 12));
      expect((next.caption, next.detail), ('Next trip', 'in 11 days, 10–12 April 2027'));
      final atColosseum = await _entryAt(trips, _rome(9, 30));
      expect((atColosseum.detail, atColosseum.timeLabel), ('Then Fori Imperiali', 'leave'));
    });

    test('lo stato del telefono ricorda se c’è un widget', () {
      const state = DeviceNotificationsState(widgetActive: true);
      expect(state.needsBackground, isTrue);
      expect(DeviceNotificationsState.fromJson(state.toJson()).widgetActive, isTrue);
      expect(const DeviceNotificationsState().needsBackground, isFalse);
    });
  });

  group('nell’app', () {
    late MemoryHomeWidgetStore store;
    late MemoryDeviceNotificationsStore deviceStore;
    late FakeScheduler scheduler;
    late FakeHomeWidgetPlatform platform;

    List<Override> overrides() => [
          homeWidgetSupportedProvider.overrideWithValue(true),
          homeWidgetStoreProvider.overrideWithValue(store),
          homeWidgetPlatformProvider.overrideWithValue(platform),
          homeWidgetTimersProvider.overrideWithValue(false),
          tripClockProvider.overrideWithValue(() => _rome(9, 30)),
          deviceNotificationsStoreProvider.overrideWithValue(deviceStore),
          backgroundSchedulerProvider.overrideWithValue(scheduler),
          backgroundSessionProvider.overrideWithValue(FakeBackgroundSession()),
          backgroundSessionIssuerProvider.overrideWithValue(() async => 'refresh-background'),
          backgroundSessionRevokerProvider.overrideWithValue((_) async {}),
        ];

    setUp(() {
      store = MemoryHomeWidgetStore();
      deviceStore = MemoryDeviceNotificationsStore();
      scheduler = FakeScheduler();
      platform = FakeHomeWidgetPlatform();
    });

    testWidgets('all’avvio scrive i dati, ridisegna e con un widget accende il controllo in background', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides());
      expect(store.last!.entryAt(_rome(9, 30)).title, 'Colosseo');
      expect(platform.refreshes, greaterThan(0));
      expect(deviceStore.state.widgetActive, isTrue);
      expect(scheduler.registered, isTrue);
    });

    testWidgets('il tocco sul widget apre il viaggio', (tester) async {
      platform.tapped = '/trips/t-roma';
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides());
      expect(find.text('Roma in primavera'), findsWidgets);
      expect(find.text('Colosseo'), findsWidgets);

      // Con l'app già aperta il tocco arriva dal canale.
      await tester.tap(find.text('Luoghi').last);
      await tester.pumpAndSettle();
      platform.handler!('/trips/t-roma');
      await tester.pumpAndSettle();
      expect(find.text('Colosseo'), findsWidgets);
    });

    testWidgets('senza widget il controllo in background resta spento; fuori dall’account invita ad accedere', (tester) async {
      platform.widgets = 0;
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: overrides());
      expect(deviceStore.state.widgetActive, isFalse);
      expect(scheduler.registered, isFalse);

      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      // Con le liste modello la pagina Account supera l'altezza del telefono.
      await tester.ensureVisible(find.text('Esci'));
      await tester.tap(find.text('Esci'));
      await tester.pumpAndSettle();
      expect(store.last!.entries.single.title, 'Accedi per vedere i tuoi viaggi');
    });
  });
}
