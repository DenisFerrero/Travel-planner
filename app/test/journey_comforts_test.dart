import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:travel_planner/core/dates.dart';
import 'package:travel_planner/core/formatting.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/notifications/application/notification_texts.dart';
import 'package:travel_planner/features/home/home_place.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/journey_widgets.dart';
import 'package:travel_planner/features/trips/presentation/journey_wizard.dart';
import 'package:travel_planner/features/trips/receipts/receipt_camera.dart';

import 'fakes_trips.dart';
import 'helpers.dart';
import 'journeys_test.dart' show openJourneys, tripWithFlight;
import 'receipt_photo_test.dart' show FakeReceiptCamera;

const _hotel = JourneyPoint(name: 'Hotel Monti', latitude: 41.8955, longitude: 12.4935);
const _parking = JourneyPoint(name: 'Parcheggio Lunga Sosta', latitude: 41.7950, longitude: 12.2500);
const _fiumicino = JourneyPoint(name: 'Roma Fiumicino', latitude: 41.8003, longitude: 12.2389);
const _lisbon = JourneyPoint(name: 'Lisbona Humberto Delgado', latitude: 38.7742, longitude: -9.1342);

/// Andata del 10 aprile in auto fino al parcheggio (piano -2, posto B14) e volo per Lisbona; ritorno del 12 con il
/// volo e, con [pickup], il ritiro dell'auto (altrimenti si aggiunge nel test). Con [photo] la foto dell'auto.
FakeTripsRepository tripWithParking({bool pickup = false, bool photo = false}) => FakeTripsRepository()
  ..attachments.addAll([
    if (photo)
      Attachment(id: 'a-auto', fileName: 'auto-20270410-1500.jpg', contentType: 'image/jpeg', size: 812000,
          uploadedBy: const PersonRef(userId: 'u-admin', displayName: 'Giulia Bianchi'), createdAt: DateTime(2027, 4, 10, 15), journeyLegId: 'jl-park'),
  ])
  ..journeys.addAll([
    FakeJourney('j-out', date: DateTime(2027, 4, 10), title: 'Andata')
      ..legs.addAll([
        ('jl-car', const JourneyLegDraft(kind: JourneyLegKind.car, from: _hotel, to: _parking, durationMinutes: 40)),
        ('jl-park', const JourneyLegDraft(kind: JourneyLegKind.parkingDrop, from: _parking, to: _parking, shuttle: true, rate: '12 € al giorno',
            openingHours: '24 ore', parkingLevel: '-2', parkingSpot: 'B14')),
        ('jl-flight', JourneyLegDraft(kind: JourneyLegKind.flight, from: _fiumicino, to: _lisbon, number: 'TP 841', departureDate: DateTime(2027, 4, 10),
            departureTime: '18:00', arrivalDate: DateTime(2027, 4, 10), arrivalTime: '19:35')),
      ]),
    FakeJourney('j-back', date: DateTime(2027, 4, 12), title: 'Ritorno')
      ..legs.addAll([
        ('jl-back', JourneyLegDraft(kind: JourneyLegKind.flight, from: _lisbon, to: _fiumicino, number: 'TP 842', departureDate: DateTime(2027, 4, 12),
            departureTime: '10:00', arrivalDate: DateTime(2027, 4, 12), arrivalTime: '13:35')),
        if (pickup) ('jl-pick', const JourneyLegDraft(kind: JourneyLegKind.parkingPickup, from: _parking, to: _parking, shuttle: true, pairedLegId: 'jl-park')),
        if (pickup) ('jl-home', const JourneyLegDraft(kind: JourneyLegKind.car, from: _parking, to: _hotel, durationMinutes: 40)),
      ]),
  ]);

void main() {
  setUpAll(tzdata.initializeTimeZones);

  Future<void> openEditor(WidgetTester tester, FakeTripsRepository trips, String journeyId, {ReceiptCamera? camera, Size size = desktopSize}) async {
    await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, overrides: [if (camera != null) receiptCameraProvider.overrideWithValue(camera)]);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await openJourneys(tester);
    await tester.tap(find.byKey(ValueKey('journey-tile-$journeyId')));
    await tester.pumpAndSettle();
  }

  Future<void> legMenu(WidgetTester tester, String legId, String item) async {
    await tester.ensureVisible(find.byKey(ValueKey('leg-menu-$legId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('leg-menu-$legId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('leg-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('leg-save')));
    await tester.pumpAndSettle();
  }

  group('modello', () {
    test('parcheggio, sosta di ritorno e biglietto da completare si leggono dal server', () {
      final trip = tripWithFlight();
      final legs = ((trip['journeys'] as List).first as Map)['legs'] as List;
      (legs[0] as Map<String, dynamic>).addAll({'kind': 'ParkingDrop', 'family': 'Stop', 'rate': '12 € al giorno', 'parkingLevel': '-2', 'parkingSpot': 'B14', 'parkingTicket': '0042'});
      (legs[1] as Map<String, dynamic>).addAll({'kind': 'ParkingPickup', 'family': 'Stop', 'pairedLegId': 'jl-1', 'needsTimes': false});
      final parsed = Trip.fromJson(trip);
      final (drop, pickup) = (parsed.journeys.single.legs[0], parsed.journeys.single.legs[1]);
      expect((drop.rate, drop.hasParkedCar, pickup.pairedLegId), ('12 € al giorno', true, 'jl-1'));
      expect(parkedCarSummary(drop), 'Piano -2 · Posto B14 · Ticket 0042');
      // Riprendendo l'auto si legge dove la si è lasciata.
      final texts = JourneyTexts(parsed, 'u-admin');
      expect(texts.details(pickup), 'TAP · Prenotazione X7K2PQ · Auto: Piano -2 · Posto B14 · Ticket 0042');
      expect(texts.details(drop), 'Tariffa 12 € al giorno · Auto: Piano -2 · Posto B14 · Ticket 0042');
    });

    test('offline si cambia dove è rimasta l\'auto, ma non su una tratta che non è un parcheggio', () {
      final trip = tripWithFlight();
      final legs = ((trip['journeys'] as List).first as Map)['legs'] as List;
      final drop = legs[0] as Map<String, dynamic>;
      drop.addAll({'kind': 'ParkingDrop', 'family': 'Stop', 'to': drop['from']});
      Map<String, dynamic> body(Map<String, dynamic> leg, Map<String, dynamic> extra) {
        Map<String, dynamic> input(Map p) => {'name': p['name'], 'latitude': p['latitude'], 'longitude': p['longitude'], 'address': p['address']};
        return {
          for (final k in ['kind', 'passengerIds', 'driverId', 'departureDate', 'departureTime', 'arrivalDate', 'arrivalTime', 'advanceMinutes', 'exitMinutes',
            'minConnectionMinutes', 'checkedBaggage', 'delayMinutes', 'durationMinutes', 'shuttle', 'shuttleMinutes', 'carrier', 'number', 'bookingCode']) k: leg[k],
          'from': input(leg['from'] as Map), 'to': input(leg['to'] as Map), ...extra,
        };
      }

      final edit = applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-1', body(drop, {'parkingSpot': ' C3 ', 'rate': '10 €'}))!;
      final saved = Trip.fromJson(edit.trip).journeys.single.legs.first;
      expect((saved.parkingSpot, saved.rate), ('C3', '10 €'));

      // Sul volo tariffa e posto non restano; la sosta dell'andata deve essere nel viaggio.
      final flight = applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', body(legs[1] as Map<String, dynamic>, {'parkingSpot': 'C3', 'rate': '10 €'}))!;
      final flightLeg = Trip.fromJson(flight.trip).journeys.single.legs[1];
      expect((flightLeg.parkingSpot, flightLeg.rate), (null, null));
      final pickup = legs[1] as Map<String, dynamic>;
      pickup.addAll({'kind': 'ParkingPickup', 'family': 'Stop', 'to': pickup['from']});
      expect(applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', body(pickup, {'pairedLegId': 'nessuna'})), isNull);
      final paired = applyOffline(trip, 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', body(pickup, {'pairedLegId': 'jl-1'}))!;
      expect(Trip.fromJson(paired.trip).journeys.single.legs[1].pairedLegId, 'jl-1');
    });

    test('il ritardo di una tratta si legge come sul telefono', () {
      AppNotification delay(int? minutes, {String? subject, String? place}) => AppNotification(
            id: 'n-1', kind: NotificationKind.journeyDelayed, tripId: 't-1', tripName: 'Spagna', actorName: 'Anna', count: 1,
            createdAt: DateTime(2027, 4, 11, 15), read: false, subject: subject, detail: '18:05', amountCents: minutes == null ? null : minutes * 100, place: place,
          );
      expect(notificationText(delay(70, subject: 'IB 1234', place: 'Hotel Prado')), 'IB 1234 in ritardo di 1 h 10: arrivo a Hotel Prado alle 18:05');
      expect(notificationText(delay(-15, subject: 'IB 1234')), 'IB 1234 in anticipo di 15 min: arrivo alle 18:05');
      expect(notificationText(delay(0)), 'Di nuovo in orario: arrivo alle 18:05');
      expect(notificationRoute(delay(30)), '/trips/t-1?section=plan');
    });

    test('la procedura propone le tratte: auto e parcheggio da casa solo per sé, volo da completare, navetta', () {
      const home = JourneyPoint(name: 'Casa', homeUserId: 'u-admin');
      final legs = wizardLegs(JourneyTemplate.carParkingFlight.apply(const WizardChoice(onward: WizardOnward.shuttle)),
          from: _fiumicino, to: _lisbon, origin: home, destination: _hotel, me: 'u-admin');
      expect([for (final l in legs) l.kind], [JourneyLegKind.car, JourneyLegKind.parkingDrop, JourneyLegKind.flight, JourneyLegKind.transit]);
      expect(legs[0].passengerIds, ['u-admin']);
      expect((legs[0].driverId, legs[1].shuttle), ('u-admin', true));
      expect((legs[2].needsTimes, legs[2].passengerIds.isEmpty), (true, true));
      expect(legs[3].notes, 'Navetta');
      // Tutto in auto: una tratta sola.
      expect(wizardLegs(const WizardChoice(main: WizardMain.car), from: _hotel, to: _lisbon).single.kind, JourneyLegKind.car);
      // Con orari e numero il biglietto nasce completo.
      final ticket = wizardLegs(const WizardChoice(approach: WizardApproach.none, onward: WizardOnward.none),
              from: _fiumicino,
              to: _lisbon,
              times: (departureDate: DateTime(2027, 4, 10), departureTime: '07:10', arrivalDate: DateTime(2027, 4, 10), arrivalTime: '09:05'),
              number: 'TP 841')
          .single;
      expect((ticket.departureTime, ticket.arrivalTime, ticket.number, ticket.needsTimes), ('07:10', '09:05', 'TP 841', false));
    });
  });

  group('editor', () {
    testWidgets('dove ho lasciato l\'auto: si scrive al parcheggio, con la foto, e si legge riprendendola', (tester) async {
      final trips = tripWithParking();
      final camera = FakeReceiptCamera(photo: (bytes: Uint8List.fromList([1, 2, 3]), fileName: 'auto-20270410-1500.jpg'));
      await openEditor(tester, trips, 'j-out', camera: camera);

      await tester.tap(find.byKey(const ValueKey('journey-step-jl-park')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('leg-rate'))).controller!.text, '12 € al giorno');
      await tester.enterText(find.byKey(const Key('leg-parking-spot')), 'C3');
      await tester.enterText(find.byKey(const Key('leg-parking-note')), 'Vicino all\'ascensore blu');
      await tester.ensureVisible(find.byKey(const Key('parked-car-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('parked-car-photo')));
      await tester.pumpAndSettle();
      expect(camera.names, ['auto']);
      await save(tester);

      final (legId, drop, _) = trips.legUpdates.last;
      expect((legId, drop.parkingLevel, drop.parkingSpot, drop.parkingNote, drop.rate), ('jl-park', '-2', 'C3', 'Vicino all\'ascensore blu', '12 € al giorno'));
      expect((trips.attachments.single.fileName, trips.attachments.single.journeyLegId), ('auto-20270410-1500.jpg', 'jl-park'));
      await tester.tap(find.byTooltip('Chiudi').last);
      await tester.pumpAndSettle();

      // Al ritorno, dopo il volo, si riprende l'auto: la sosta dell'andata è già scelta e ne mostra i dati.
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-back')));
      await tester.pumpAndSettle();
      await legMenu(tester, 'jl-back', 'Aggiungi dopo');
      await tester.tap(find.text('Sosta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('leg-kind-ParkingPickup')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('parked-car-jl-park')), findsOneWidget);
      expect(find.text('Piano -2 · Posto C3'), findsOneWidget);
      expect(find.text('Vicino all\'ascensore blu'), findsWidgets);
      expect(find.byKey(ValueKey('parked-photo-${trips.attachments.single.id}')), findsOneWidget);
      await save(tester);
      final pickup = trips.journeys.last.legs.last.$2;
      expect((pickup.kind, pickup.pairedLegId, pickup.parkingSpot), (JourneyLegKind.parkingPickup, 'jl-park', null));
    });

    testWidgets('"Crea il ritorno": tratte rovesciate, biglietto da completare', (tester) async {
      final trips = tripWithParking();
      await openEditor(tester, trips, 'j-out');

      await tester.ensureVisible(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-reverse-create')));
      await tester.pumpAndSettle();

      final back = trips.journeys.last;
      expect((trips.journeys.length, back.date), (3, DateTime(2027, 4, 12)));
      expect([for (final (_, l) in back.legs) l.kind], [JourneyLegKind.flight, JourneyLegKind.parkingPickup, JourneyLegKind.car]);
      expect((back.legs[0].$2.needsTimes, back.legs[0].$2.number, back.legs[1].$2.pairedLegId), (true, null, 'jl-park'));
      // L'editor passa al ritorno, con il volo da completare.
      expect(find.text('Ritorno creato: completa i biglietti con orari e numero.'), findsOneWidget);
      expect(find.text('Orari da completare'), findsOneWidget);
      expect(find.byKey(ValueKey('leg-card-${back.legs[0].$1}')), findsOneWidget);
    });

    testWidgets('"Crea il ritorno" con gli orari del biglietto: il volo nasce completo', (tester) async {
      final trips = tripWithParking();
      await openEditor(tester, trips, 'j-out');

      await tester.ensureVisible(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      // Un solo biglietto: orari e numero si possono scrivere già qui; con una sola ora si chiede l'altra.
      expect(find.text('Orari del biglietto, se li sai già'), findsOneWidget);
      await tester.tap(find.byKey(const Key('journey-reverse-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-reverse-create')));
      await tester.pumpAndSettle();
      expect(find.text("Indica l'ora di partenza e di arrivo del biglietto."), findsOneWidget);
      await tester.tap(find.byKey(const Key('journey-reverse-arrival-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('journey-reverse-number')), 'TP 842');
      await tester.tap(find.byKey(const Key('journey-reverse-create')));
      await tester.pumpAndSettle();

      final flight = trips.journeys.last.legs.first.$2;
      expect((flight.kind, flight.departureDate, flight.departureTime, flight.arrivalTime, flight.number, flight.needsTimes),
          (JourneyLegKind.flight, DateTime(2027, 4, 12), '09:00', '09:00', 'TP 842', false));
      expect(find.text('Ritorno creato con gli orari del biglietto.'), findsOneWidget);
      expect(find.text('Orari da completare'), findsNothing);
    });

    testWidgets('ritardo di una tratta: si indica dal menu e si vede sulla tratta', (tester) async {
      final trips = tripWithParking();
      await openEditor(tester, trips, 'j-out');

      // Solo i biglietti con gli orari hanno il ritardo; parcheggio e auto no.
      await tester.tap(find.byKey(const ValueKey('leg-menu-jl-car')));
      await tester.pumpAndSettle();
      expect(find.text('Indica un ritardo'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await legMenu(tester, 'jl-flight', 'Indica un ritardo');
      await tester.tap(find.byKey(const ValueKey('leg-delay-30')));
      await tester.pumpAndSettle();
      expect(trips.delays, [('jl-flight', 30)]);
      expect(find.text('In ritardo di 30 min'), findsOneWidget);
      expect(find.text('Ritardo indicato: chi fa la tratta riceve un avviso.'), findsOneWidget);

      // Di nuovo in orario.
      await legMenu(tester, 'jl-flight', 'Indica un ritardo');
      await tester.tap(find.byKey(const Key('leg-delay-clear')));
      await tester.pumpAndSettle();
      expect(trips.delays.last, ('jl-flight', 0));
      expect(find.text('In ritardo di 30 min'), findsNothing);
    });

    testWidgets('"Aggiungi come spesa": spesa precompilata e collegata alla tratta, l\'importo a mano', (tester) async {
      final trips = tripWithParking();
      await openEditor(tester, trips, 'j-out');

      await legMenu(tester, 'jl-park', 'Aggiungi come spesa');
      expect(find.byKey(const Key('expense-leg')), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('expense-description'))).controller!.text, 'Lascia l\'auto al parcheggio · Parcheggio Lunga Sosta');
      expect(tester.widget<TextField>(find.byKey(const Key('expense-amount'))).controller!.text, isEmpty);
      // C-545: il cursore è sull'importo, l'unico campo da scrivere.
      expect(tester.widget<EditableText>(find.descendant(of: find.byKey(const Key('expense-amount')), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
      expect(tester.widget<EditableText>(find.descendant(of: find.byKey(const Key('expense-description')), matching: find.byType(EditableText))).focusNode.hasFocus, isFalse);
      await tester.enterText(find.byKey(const Key('expense-amount')), '36');
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();

      final expense = trips.expenses.single;
      expect((expense.journeyLegId, expense.category, expense.amountCents, expense.dayId), ('jl-park', ExpenseCategory.transport, 3600, 'd-1'));
      expect(find.text('Spesa segnata: 36,00 €'), findsOneWidget);
    });

    testWidgets('procedura da un modello rapido: tre domande, tratte proposte e ultima scelta ricordata', (tester) async {
      final trips = FakeTripsRepository();
      final offline = memoryOfflineStore();
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips, offline: offline);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await openJourneys(tester);
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-template-carParkingFlight')));
      await tester.pumpAndSettle();

      Future<void> pick(String key, String place) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(place).last);
        await tester.pumpAndSettle();
      }

      // Con cosa: il volo è già scelto dal modello; senza aeroporti non si va avanti.
      expect(find.text('Domanda 1 di 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli da dove si parte e dove si arriva.'), findsOneWidget);
      await pick('wizard-from', 'Colosseo');
      await pick('wizard-to', 'Terrazza del Pincio');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      // Come si arriva: auto e parcheggio dal modello.
      expect(find.text('Come arrivi a Colosseo?'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('wizard-approach-carParking'))).selected, isTrue);
      await pick('wizard-origin', 'Pantheon');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      // Come si prosegue: a piedi fino ai Musei Vaticani.
      await tester.tap(find.byKey(const ValueKey('wizard-onward-walk')));
      await pick('wizard-destination', 'Musei Vaticani');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();

      final legs = [for (final (_, l) in trips.journeys.single.legs) l];
      expect([for (final l in legs) l.kind], [JourneyLegKind.car, JourneyLegKind.parkingDrop, JourneyLegKind.flight, JourneyLegKind.walk]);
      expect((legs[0].from.name, legs[1].from.name, legs[2].to.name, legs[3].to.name), ('Pantheon', 'Colosseo', 'Terrazza del Pincio', 'Musei Vaticani'));
      expect(legs[2].needsTimes, isTrue);
      expect(find.text('Orari da completare'), findsOneWidget);

      final last = await inFakeTime(tester, () => lastWizardChoice(offline));
      expect((last.main, last.approach, last.onward), (WizardMain.flight, WizardApproach.carParking, WizardOnward.walk));
    });

    testWidgets('procedura con gli orari del biglietto: servono tutte e due le ore, il volo nasce completo', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips, offline: memoryOfflineStore());
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await openJourneys(tester);
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-template-flightShuttle')));
      await tester.pumpAndSettle();
      for (final (key, place) in [('wizard-from', 'Colosseo'), ('wizard-to', 'Terrazza del Pincio')]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(place).last);
        await tester.pumpAndSettle();
      }
      expect(find.text('Orari del biglietto, se li sai già'), findsOneWidget);
      // Solo l'ora di partenza: non si va avanti.
      await tester.tap(find.byKey(const Key('wizard-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      expect(find.text("Indica l'ora di partenza e di arrivo del biglietto."), findsOneWidget);
      // Volo notturno: arrivo il giorno dopo, con il numero.
      final arrivalDate = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('wizard-arrival-date-'));
      await tester.tap(arrivalDate);
      await tester.pumpAndSettle();
      // C-544: niente giorni prima della partenza (la vigilia del viaggio).
      // Anche il giorno prima (la linea del cambio di data), non quello ancora prima.
      expect(find.text(Fmt.shortDate(DateTime(2027, 4, 9))), findsOneWidget);
      expect(find.text(Fmt.shortDate(DateTime(2027, 4, 8))), findsNothing);
      final day2 = Fmt.shortDate(DateTime(2027, 4, 11));
      await tester.tap(find.text(day2).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-arrival-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('wizard-number')), 'AZ 610');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('wizard-approach-none')));
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('wizard-onward-none')));
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();

      final flight = trips.journeys.single.legs.single.$2;
      expect((flight.kind, flight.departureTime, flight.arrivalTime, flight.number, flight.needsTimes), (JourneyLegKind.flight, '09:00', '09:00', 'AZ 610', false));
      expect(daysBetween(flight.departureDate!, flight.arrivalDate!), 1);
      expect(find.text('Orari da completare'), findsNothing);
    });

    testWidgets('sul telefono l\'errore della procedura si porta in vista', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(), offline: memoryOfflineStore());
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await openJourneys(tester);
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-template-flightShuttle')));
      await tester.pumpAndSettle();
      for (final (key, place) in [('wizard-from', 'Colosseo'), ('wizard-to', 'Terrazza del Pincio')]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(place).last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(const Key('wizard-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('wizard-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      expect(find.text("Indica l'ora di partenza e di arrivo del biglietto.").hitTestable(), findsOneWidget);
    });

    testWidgets('la procedura sul telefono e con "Treno + volo" chiede la stazione, non la Casa', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips, home: FakeHomeRepository(const HomePlace(name: 'Casa mia', latitude: 41.93, longitude: 12.52)));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await openJourneys(tester);
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-template-trainFlight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Colosseo').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terrazza del Pincio').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      // Il primo spostamento proporrebbe la Casa, ma il treno parte da una stazione.
      expect(find.text('Stazione di partenza'), findsOneWidget);
      expect(find.byKey(const ValueKey('wizard-origin-suggest-La tua casa')), findsNothing);
      String origin() => tester.widgetList<Text>(find.descendant(of: find.byKey(const Key('wizard-origin')), matching: find.byType(Text))).last.data!;
      expect(origin(), 'Scegli il luogo');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
      expect(find.text('Indica da dove parti.'), findsOneWidget);
      // Con l'auto la Casa torna come partenza di base.
      await tester.tap(find.byKey(const ValueKey('wizard-approach-carParking')));
      await tester.pumpAndSettle();
      expect(origin(), 'La tua casa');
      // C-544: di nuovo in treno, né la Casa né l'alloggio come stazione.
      await tester.tap(find.byKey(const ValueKey('wizard-approach-train')));
      await tester.pumpAndSettle();
      expect(origin(), 'Scegli il luogo');
      expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('wizard-origin-suggest-')), findsNothing);
    });
  });
}
