import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/home/home_place.dart';
import 'package:travel_planner/features/home/travel_documents.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/trips/application/navigation.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/journey_widgets.dart';

import 'fakes_trips.dart';
import 'helpers.dart';
import 'journeys_test.dart' show openJourneys, tripWithFlight;
import 'today_test.dart' show FakeNavigationLauncher;

const _hotel = JourneyPoint(name: 'Hotel Monti', latitude: 41.8955, longitude: 12.4935);
const _parking = JourneyPoint(name: 'Parcheggio Lunga Sosta', latitude: 41.7950, longitude: 12.2500);
const _fiumicino = JourneyPoint(name: 'Roma Fiumicino', latitude: 41.8003, longitude: 12.2389);
const _lisbon = JourneyPoint(name: 'Lisbona Humberto Delgado', latitude: 38.7742, longitude: -9.1342);

/// L'ultimo giorno (12 aprile): Giulia in auto fino al parcheggio con la navetta, Marco in taxi, ritrovo al volo
/// delle 18:00 con check-in online dal giorno prima e la franchigia bagagli.
FakeTripsRepository tripDayOfTravel() => FakeTripsRepository()
  ..journeys.add(FakeJourney('j-day', date: DateTime(2027, 4, 12), title: 'Verso Lisbona')
    ..legs.addAll([
      ('jl-car', const JourneyLegDraft(kind: JourneyLegKind.car, from: _hotel, to: _parking, durationMinutes: 40, passengerIds: ['u-admin'])),
      ('jl-park', const JourneyLegDraft(kind: JourneyLegKind.parkingDrop, from: _parking, to: _parking, shuttle: true, shuttleMinutes: 10, passengerIds: ['u-admin'])),
      ('jl-taxi', const JourneyLegDraft(kind: JourneyLegKind.taxi, from: _hotel, to: _fiumicino, durationMinutes: 45, passengerIds: ['u-2'])),
      ('jl-flight', JourneyLegDraft(kind: JourneyLegKind.flight, from: _fiumicino, to: _lisbon, number: 'TP 841', departureDate: DateTime(2027, 4, 12),
          departureTime: '18:00', arrivalDate: DateTime(2027, 4, 12), arrivalTime: '19:35', checkInHours: 24, checkInUrl: 'https://www.flytap.com/check-in',
          baggageAllowance: '1 bagaglio a mano 8 kg')),
    ]));

/// Il viaggio del server finto con lo spostamento in volo, su tre giornate (10–12 aprile).
Map<String, dynamic> _threeDays() {
  final json = tripWithFlight();
  final day = (json['days'] as List).first as Map<String, dynamic>;
  json['endDate'] = '2027-04-12';
  json['days'] = [
    day,
    for (final (i, date) in [(2, '2027-04-11'), (3, '2027-04-12')]) {...day, 'id': 'd-$i', 'date': date, 'stops': <dynamic>[], 'journeys': <dynamic>[]},
  ];
  return json;
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('calcoli', () {
    test('documenti: passaporto dove la carta non basta e scadenze prima della fine del viaggio', () {
      final json = _threeDays();
      json['countries'] = [
        {'code': 'IT', 'place': 'Hotel Monti'},
        {'code': 'GB', 'place': 'London Heathrow'},
      ];
      final trip = Trip.fromJson(json);
      final idCard = TravelDocument(kind: TravelDocumentKind.idCard, country: 'IT', expiresOn: DateTime(2027, 4, 11));
      expect(documentWarnings(trip, [idCard]), [
        'Per London Heathrow (Regno Unito) serve il passaporto, valido fino alla fine del viaggio.',
        "Carta d'identità (Italia) scade il dom 11 apr, prima della fine del viaggio.",
      ]);
      // Già scaduta prima del viaggio: la frase va bene per ogni documento (la carta, il passaporto).
      final old = TravelDocument(kind: TravelDocumentKind.idCard, country: 'IT', expiresOn: DateTime(2027, 1, 31));
      expect(documentWarnings(trip, [old]), contains("Carta d'identità (Italia) ha superato la scadenza del dom 31 gen."));
      // Con il passaporto valido resta solo la carta; la patente conta solo con l'auto, il visto solo per i suoi paesi.
      final passport = TravelDocument(kind: TravelDocumentKind.passport, country: 'IT', expiresOn: DateTime(2030, 1, 1));
      final licence = TravelDocument(kind: TravelDocumentKind.drivingLicence, country: 'IT', expiresOn: DateTime(2027, 1, 1));
      final visa = TravelDocument(kind: TravelDocumentKind.visa, country: 'US', expiresOn: DateTime(2027, 1, 1));
      expect(documentWarnings(trip, [passport, licence, visa]), isEmpty);
      // Tutto in Italia: niente passaporto.
      json['countries'] = [
        {'code': 'IT', 'place': 'Hotel Monti'},
      ];
      expect(documentWarnings(Trip.fromJson(json), const []), isEmpty);
    });

    test('fuso della giornata: rispetto al giorno prima, il primo rispetto alla Casa', () {
      final json = _threeDays();
      final days = json['days'] as List;
      (days[1] as Map)['timeZone'] = 'Europe/Lisbon';
      final trip = Trip.fromJson(json);
      expect(zoneShiftMinutes(trip, trip.days[0]), isNull);
      expect(zoneShiftMinutes(trip, trip.days[0], homeZone: 'America/New_York'), 360);
      expect(zoneShiftMinutes(trip, trip.days[1]), -60);
      expect(zoneShiftMinutes(trip, trip.days[2]), 60);
    });

    test('promemoria sui passi: navetta, imbarco e check-in online, solo per i propri', () async {
      final trip = await tripDayOfTravel().get('t-roma');
      final reminders = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: 'u-admin');
      Reminder? find(String title) => reminders.where((r) => r.title.startsWith(title)).firstOrNull;
      // Volo alle 18:00 di Roma (16:00 UTC): check-in dalle 18:00 del giorno prima, imbarco verso le 17:20.
      expect(find('Check-in online aperto')!.at.toUtc(), DateTime.utc(2027, 4, 11, 16));
      expect(find('Imbarco a breve')!.body, 'Imbarco verso le 17:20, partenza alle 18:00');
      expect(find('Imbarco a breve')!.at.toUtc(), DateTime.utc(2027, 4, 12, 15, 5));
      final shuttle = find('Navetta')!;
      expect(shuttle.body, startsWith('La navetta per il terminal parte alle 15:50 da Parcheggio Lunga Sosta'));
      // Marco non lascia l'auto: niente navetta, ma l'imbarco sì.
      final marco = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: 'u-2');
      expect(marco.where((r) => r.title.startsWith('Navetta')), isEmpty);
      expect(marco.where((r) => r.title.startsWith('Imbarco')), hasLength(1));
    });

    test('offline il passo si segna per chi lo fa, non per una tratta di altri', () {
      final trip = tripWithFlight(taxiPassengers: ['u-anna']);
      final edit = applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2/progress', {'done': true, 'at': '2027-04-10T16:05:00Z', 'userId': 'u-admin'})!;
      expect(Trip.fromJson(edit.trip).journeys.single.legs[1].doneBy['u-admin'], DateTime.utc(2027, 4, 10, 16, 5));
      expect(edit.label, 'Passo fatto: TP 841');
      expect(applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-1/progress', {'done': true, 'userId': 'u-admin'}), isNull);
      final undone = applyOffline(edit.trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2/progress', {'done': false, 'userId': 'u-admin'})!;
      expect(Trip.fromJson(undone.trip).journeys.single.legs[1].doneBy, isEmpty);
    });

    test('stato del ritrovo: chi ha fatto l\'ultima tratta sua è arrivato', () {
      final arrived = DateTime.utc(2027, 4, 12, 13, 30);
      final journey = Journey(id: 'j', date: DateTime(2027, 4, 12), meetingLegId: 'f', legs: [
        JourneyLeg(id: 'a', position: 0, kind: JourneyLegKind.car, from: _hotel, to: _parking, passengerIds: const ['u-admin'], doneBy: {'u-admin': arrived}),
        JourneyLeg(id: 'b', position: 1, kind: JourneyLegKind.taxi, from: _hotel, to: _fiumicino, passengerIds: const ['u-2']),
        const JourneyLeg(id: 'f', position: 2, kind: JourneyLegKind.flight, from: _fiumicino, to: _lisbon),
      ]);
      expect(meetingStatus(journey), [('u-admin', arrived), ('u-2', null)]);
    });
  });

  group('schermate', () {
    testWidgets('Oggi passo per passo: fatto, Naviga sul passo attuale, check-in aperto, ritardo e ritrovo', (tester) async {
      final trips = tripDayOfTravel();
      final launcher = FakeNavigationLauncher();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips, overrides: [
        // Le 13:00 del 12 aprile a Roma.
        tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 12, 11)),
        navigationLauncherProvider.overrideWithValue(launcher),
      ]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('today-journey-j-day'));
      await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();

      // Giulia vede i suoi passi (non il taxi di Marco), la franchigia e il check-in, aperto dalle 18:00 di ieri.
      expect(find.descendant(of: card, matching: find.byKey(const ValueKey('today-step-jl-taxi'))), findsNothing);
      expect(find.descendant(of: card, matching: find.text('0 di 3 passi fatti')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('1 bagaglio a mano 8 kg')), findsOneWidget);
      expect(find.byKey(const ValueKey('step-checkin-jl-flight')), findsOneWidget);
      expect(find.text('Marco Rossi: in arrivo'), findsOneWidget);

      // Naviga sul passo attuale: l'auto va al parcheggio.
      await tester.ensureVisible(find.byKey(const ValueKey('step-navigate-jl-car')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('step-navigate-jl-car')));
      await tester.pumpAndSettle();
      expect(launcher.targets, ['Parcheggio Lunga Sosta']);

      // Fatta l'auto, il passo attuale è il parcheggio; fatti tutti e due, Giulia è al ritrovo.
      await tester.ensureVisible(find.byKey(const ValueKey('step-done-jl-car')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('step-done-jl-car')));
      await tester.pumpAndSettle();
      expect(trips.legsDone['jl-car']!.keys, ['u-admin']);
      expect(find.byKey(const ValueKey('step-navigate-jl-park')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('step-done-jl-park')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('step-done-jl-park')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tu: al ritrovo dalle'), findsOneWidget);
      expect(find.text('2 di 3 passi fatti'), findsOneWidget);

      // Sul volo, passo attuale, il ritardo.
      await tester.ensureVisible(find.byKey(const ValueKey('step-delay-jl-flight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('step-delay-jl-flight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('leg-delay-30')));
      await tester.pumpAndSettle();
      expect(trips.delays, [('jl-flight', 30)]);

      // Tolto il segno dal parcheggio, torna da fare.
      await tester.ensureVisible(find.byKey(const ValueKey('step-done-jl-park')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('step-done-jl-park')));
      await tester.pumpAndSettle();
      expect(trips.legsDone['jl-park'], isEmpty);
    });

    testWidgets('bagagli: franchigia dei biglietti e liquidi in busta con un volo', (tester) async {
      final trips = tripDayOfTravel();
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();

      expect(find.text('Volo TP 841: 1 bagaglio a mano 8 kg'), findsOneWidget);
      await tester.tap(find.byKey(const Key('packing-liquids')));
      await tester.pumpAndSettle();
      expect(trips.checklist.map((i) => i.text), contains('Liquidi in busta trasparente (max 100 ml ciascuno)'));
      // Con la voce in lista la proposta sparisce.
      expect(find.byKey(const Key('packing-liquids')), findsNothing);
    });

    testWidgets('documenti nell\'account e avviso negli spostamenti', (tester) async {
      // Una carta che scade prima della fine del viaggio: l'avviso negli spostamenti (il Portogallo la accetta).
      final home = FakeHomeRepository(const HomePlace(name: 'Casa', latitude: 45.07, longitude: 7.68))
        ..documents = [TravelDocument(kind: TravelDocumentKind.idCard, country: 'IT', expiresOn: DateTime(2027, 4, 11))];
      final trips = tripDayOfTravel()..countries = const [TripCountry(code: 'IT', place: 'Hotel Monti'), TripCountry(code: 'PT', place: 'Lisbona Humberto Delgado')];
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips, home: home);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await openJourneys(tester);
      expect(find.byKey(const Key('document-warnings')), findsOneWidget);
      expect(find.textContaining("Carta d'identità (Italia) scade il"), findsOneWidget);
      expect(find.textContaining('passaporto'), findsNothing);
      await tester.tap(find.byTooltip('Chiudi').last);
      await tester.pumpAndSettle();

      // Nell'account si aggiunge un passaporto.
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('travel-document-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('travel-document-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('travel-document-kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Passaporto').last);
      await tester.pumpAndSettle();
      // Senza scadenza non si salva.
      expect(tester.widget<FilledButton>(find.byKey(const Key('travel-document-save'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('travel-document-expires')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('travel-document-save')));
      await tester.pumpAndSettle();
      expect([for (final d in home.documents) (d.kind, d.country)], [(TravelDocumentKind.idCard, 'IT'), (TravelDocumentKind.passport, 'IT')]);
      expect(find.byKey(const ValueKey('travel-document-1')), findsOneWidget);
    });
  });
}
