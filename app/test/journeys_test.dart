import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/core/dates.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/trips/application/navigation.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';
import 'package:travel_planner/features/trips/presentation/ticket_times_fields.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';
import 'today_test.dart' show FakeNavigationLauncher;
import 'trip_planning_test.dart' show openRomeTrip;

Map<String, dynamic> _time(String date, String time, String zone, String at) => {'date': date, 'time': time, 'timeZone': zone, 'at': at};

Map<String, dynamic> _point(String name, double lat, double lon, String zone) =>
    {'name': name, 'latitude': lat, 'longitude': lon, 'address': null, 'timeZone': zone, 'homeUserId': null};

/// Viaggio del server finto con uno spostamento: taxi dall'hotel (all'indietro dal volo) e volo Roma – Lisbona
/// (18:00 – 19:35 locali), alla fine della giornata dopo le tappe; [anchored] falso = senza biglietti.
Map<String, dynamic> tripWithFlight({bool anchored = true, List<String> taxiPassengers = const []}) {
  final trip = tripJson();
  trip['members'] = [
    {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
    {'userId': 'u-anna', 'email': 'anna@example.com', 'displayName': 'Anna Verdi', 'role': 'Editor'},
  ];
  trip['journeys'] = [
    {
      'id': 'j-1', 'title': null, 'notes': null, 'date': '2027-04-10', 'meetingNote': null, 'meetingTime': null, 'anchored': anchored,
      'origin': _point('Hotel Monti', 41.89, 12.49, 'Europe/Rome'), 'destination': _point('Lisbona', 38.7742, -9.1342, 'Europe/Lisbon'),
      'leaveBy': _time('2027-04-10', '15:15', 'Europe/Rome', '2027-04-10T15:15:00+02:00'),
      'departure': _time('2027-04-10', '15:15', 'Europe/Rome', '2027-04-10T15:15:00+02:00'),
      'arrival': _time('2027-04-10', '19:35', 'Europe/Lisbon', '2027-04-10T19:35:00+01:00'),
      'ready': _time('2027-04-10', '20:05', 'Europe/Lisbon', '2027-04-10T20:05:00+01:00'),
      'people': [
        {
          'userId': null, 'firstLegId': 'jl-1', 'lastLegId': 'jl-2',
          'leaveBy': _time('2027-04-10', '15:15', 'Europe/Rome', '2027-04-10T15:15:00+02:00'),
          'departure': _time('2027-04-10', '15:15', 'Europe/Rome', '2027-04-10T15:15:00+02:00'),
          'arrival': _time('2027-04-10', '19:35', 'Europe/Lisbon', '2027-04-10T19:35:00+01:00'),
          'ready': _time('2027-04-10', '20:05', 'Europe/Lisbon', '2027-04-10T20:05:00+01:00'),
        },
      ],
      'legs': [
        {
          'id': 'jl-1', 'position': 0, 'kind': 'Taxi', 'family': 'Free', 'from': _point('Hotel Monti', 41.89, 12.49, 'Europe/Rome'),
          'to': _point('Roma Fiumicino', 41.8003, 12.2389, 'Europe/Rome'), 'passengerIds': taxiPassengers, 'driverId': null,
          'departureDate': null, 'departureTime': null, 'arrivalDate': null, 'arrivalTime': null, 'carrier': null, 'number': null, 'bookingCode': null,
          'seats': null, 'terminal': null, 'notes': null, 'advanceMinutes': null, 'exitMinutes': null, 'minConnectionMinutes': null, 'checkedBaggage': false,
          'delayMinutes': 0, 'durationMinutes': 45, 'shuttle': false, 'shuttleMinutes': null,
          'departure': _time('2027-04-10', '15:15', 'Europe/Rome', '2027-04-10T15:15:00+02:00'),
          'arrival': _time('2027-04-10', '16:00', 'Europe/Rome', '2027-04-10T16:00:00+02:00'),
          'scheduledMinutes': 45, 'direction': 'Backward', 'advance': 0, 'exit': 0, 'minConnection': 0, 'lateMinutes': 0, 'waitMinutes': 0,
        },
        {
          'id': 'jl-2', 'position': 1, 'kind': 'Flight', 'family': 'Ticketed', 'from': _point('Roma Fiumicino', 41.8003, 12.2389, 'Europe/Rome'),
          'to': _point('Lisbona', 38.7742, -9.1342, 'Europe/Lisbon'), 'passengerIds': <String>[], 'driverId': null,
          'departureDate': '2027-04-10', 'departureTime': '18:00', 'arrivalDate': '2027-04-10', 'arrivalTime': '19:35', 'carrier': 'TAP', 'number': 'TP 841',
          'bookingCode': 'X7K2PQ', 'seats': null, 'terminal': null, 'notes': null, 'advanceMinutes': null, 'exitMinutes': null, 'minConnectionMinutes': null,
          'checkedBaggage': false, 'delayMinutes': 0, 'durationMinutes': null, 'shuttle': false, 'shuttleMinutes': null,
          'departure': _time('2027-04-10', '18:00', 'Europe/Rome', '2027-04-10T18:00:00+02:00'),
          'arrival': _time('2027-04-10', '19:35', 'Europe/Lisbon', '2027-04-10T19:35:00+01:00'),
          'scheduledMinutes': 155, 'direction': 'Fixed', 'advance': 120, 'exit': 30, 'minConnection': 60, 'lateMinutes': 0, 'waitMinutes': 0,
        },
      ],
    },
  ];
  final day = (trip['days'] as List).first as Map<String, dynamic>;
  day['journeys'] = [
    {
      'journeyId': 'j-1', 'position': 3, 'inbound': false, 'continues': false, 'placed': false, 'leaveByMinute': 915, 'departureMinute': 915,
      'arrivalMinute': 1175, 'readyMinute': 1205, 'approachLeg': null, 'approachArrivalMinute': 900, 'lateMinutes': 0,
    },
  ];
  return trip;
}

Map<String, dynamic> legBody(Map<String, dynamic> trip, {String? departureTime, String? bookingCode = 'Y9Z', List<String>? passengers}) {
  final leg = (((trip['journeys'] as List).first as Map)['legs'] as List)[1] as Map<String, dynamic>;
  Map<String, dynamic> input(Map p) => {'name': p['name'], 'latitude': p['latitude'], 'longitude': p['longitude'], 'address': p['address']};
  return {
    'kind': leg['kind'], 'from': input(leg['from'] as Map), 'to': input(leg['to'] as Map), 'passengerIds': passengers ?? leg['passengerIds'],
    'driverId': null, 'departureDate': leg['departureDate'], 'departureTime': departureTime ?? leg['departureTime'], 'arrivalDate': leg['arrivalDate'],
    'arrivalTime': leg['arrivalTime'], 'carrier': 'TAP Air Portugal', 'number': 'TP 841', 'bookingCode': bookingCode, 'seats': '12A', 'terminal': '1',
    'notes': null, 'advanceMinutes': null, 'exitMinutes': null, 'minConnectionMinutes': null, 'checkedBaggage': false, 'delayMinutes': 0,
    'durationMinutes': null, 'shuttle': false, 'shuttleMinutes': null,
  };
}

Future<void> openJourneys(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Spostamenti').last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('modello e calcoli', () {
    test('lo spostamento si legge con orari locali, ritrovo, persone e Case', () {
      final trip = Trip.fromJson(tripWithFlight(taxiPassengers: ['u-admin']));
      final journey = trip.journeys.single;
      expect(journey.displayTitle(), 'Hotel Monti – Lisbona');
      expect(journey.tickets.single.title, 'Volo TP 841');
      expect(journey.tickets.single.crossesTimeZones, isTrue);
      expect(journey.legsOf('u-admin').length, 2);
      expect(journey.legsOf('u-anna').map((l) => l.id), ['jl-2']);
      expect(journey.personOf('u-anna')!.firstLegId, 'jl-1');
      expect(journey.leaveBy!.minuteOf(DateTime(2027, 4, 10)), 915);
      expect(Journey.placeName(const JourneyPoint(name: 'Casa', homeUserId: 'u-anna'), nameOf: trip.memberName, me: 'u-admin'), 'Casa di Anna Verdi');
      expect(Journey.placeName(const JourneyPoint(name: 'Casa', homeUserId: 'u-admin'), nameOf: trip.memberName, me: 'u-admin'), 'La tua casa');
      expect(trip.days.single.journeysAt(3).single.journeyId, 'j-1');
    });

    test('C-543: il giorno di arrivo si sceglie dalla vigilia della partenza a tre giorni dopo, dentro il viaggio', () {
      final trip = Trip.fromJson(tripWithFlight());
      final days = [for (var d = addDays(trip.startDate, -1); !d.isAfter(addDays(trip.endDate, 1)); d = addDays(d, 1)) d];
      expect(ticketDays(trip, trip.startDate), days);
      final departure = trip.startDate;
      final arrivals = ticketDays(trip, departure, departure: departure);
      // La vigilia serve attraversando la linea del cambio di data verso est.
      expect(arrivals.first, addDays(departure, -1));
      expect(arrivals.every((d) => !d.isBefore(addDays(departure, -1)) && daysBetween(departure, d) <= maxArrivalDays), isTrue);
      expect(arrivals, contains(addDays(departure, 1)));
      // Un arrivo già salvato fuori dai giorni resta tra le scelte.
      expect(ticketDays(trip, addDays(departure, -2), departure: departure).first, addDays(departure, -2));
    });

    test('offline si cambiano i dettagli della tratta, non orari né chi viaggia', () {
      final edit = applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', legBody(tripWithFlight()))!;
      final leg = (((edit.trip['journeys'] as List).first as Map)['legs'] as List)[1];
      expect((leg['carrier'], leg['bookingCode'], leg['seats'], leg['terminal']), ('TAP Air Portugal', 'Y9Z', '12A', '1'));
      expect(edit.label, 'Spostamento Roma Fiumicino – Lisbona modificato');

      expect(applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', legBody(tripWithFlight(), departureTime: '17:00')), isNull);
      expect(applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/journeys/j-1/legs/jl-2', legBody(tripWithFlight(), passengers: ['u-anna'])), isNull);
      expect(applyOffline(tripWithFlight(), 'POST', '/api/trips/t-1/journeys/j-1/legs', legBody(tripWithFlight())), isNull);
      expect(applyOffline(tripWithFlight(), 'DELETE', '/api/trips/t-1/journeys/j-1/legs/jl-2', null), isNull);
    });

    test('offline si cambiano titolo e note dello spostamento, non l’ora del ritrovo', () {
      final edit = applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/journeys/j-1', {'title': 'Ritorno', 'notes': 'Check-in online', 'meetingNote': null, 'meetingTime': null})!;
      expect(((edit.trip['journeys'] as List).first as Map)['title'], 'Ritorno');
      expect(edit.label, 'Spostamento “Ritorno” modificato');
      expect(applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/journeys/j-1', {'title': 'Ritorno', 'meetingTime': '15:00'}), isNull);
    });

    test('offline: le tappe spostano l’arrivo all’hotel e l’avviso, ma l’ora d’inizio con uno spostamento serve online', () {
      final trip = tripWithFlight();
      final day = (trip['days'] as List).first as Map<String, dynamic>;
      // Tappa più lunga: si arriva in hotel dopo le 15:15 del taxi.
      final edit = applyOffline(trip, 'PUT', '/api/trips/t-1/stops/s-3', {'name': 'Pantheon', 'durationMinutes': 400, 'fixedTime': null, 'notes': null})!;
      final block = ((edit.trip['days'] as List).first['journeys'] as List).first as Map;
      expect(block['lateMinutes'], greaterThan(0));
      expect(TripDay.fromJson((edit.trip['days'] as List).first as Map<String, dynamic>).lateForJourney, block['lateMinutes']);

      Map<String, dynamic> body(String startTime) => {'title': 'Roma antica', 'startTime': startTime, 'defaultMode': 'Walk', 'start': {'kind': 'Auto'}, 'end': {'kind': 'Auto'}};
      expect(applyOffline(trip, 'PATCH', '/api/trips/t-1/days/d-1', body(day['startTime'] as String)), isNotNull);
      expect(applyOffline(trip, 'PATCH', '/api/trips/t-1/days/d-1', body('08:30')), isNull);
      // Senza biglietti gli orari dello spostamento dipendono dalle tappe: anche le tappe servono online.
      expect(applyOffline(tripWithFlight(anchored: false), 'PUT', '/api/trips/t-1/stops/s-3', {'name': 'Pantheon', 'durationMinutes': 60}), isNull);
    });

    test('promemoria per uscire in tempo, nel fuso della partenza, solo a chi viaggia', () {
      final trip = Trip.fromJson(tripWithFlight(taxiPassengers: ['u-admin']));
      final reminders = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: 'u-admin');
      final journey = reminders.singleWhere((r) => r.title.contains('Lisbona'));
      // Taxi alle 15:15 di Roma (13:15 UTC), mezz'ora di preavviso.
      expect(journey.at.toUtc(), DateTime.utc(2027, 4, 10, 12, 45));
      expect(journey.title, 'Tra 30 min si parte: Hotel Monti – Lisbona');
      expect(journey.body, 'Uscire alle 15:15 da Hotel Monti (Taxi)');
      // Anna non prende il taxi: per lei vale l'ora in cui essere in aeroporto (le 16:00).
      final anna = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: 'u-anna');
      expect(anna.where((r) => r.title.contains('Lisbona')), isNotEmpty);
      // Senza biglietti né partenza fissa niente promemoria: gli orari dipendono dalla giornata.
      expect(computeReminders([Trip.fromJson(tripWithFlight(anchored: false))], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30)
          .where((r) => r.title.contains('Lisbona')), isEmpty);
    });

    test('un documento collegato a una tratta la nomina', () {
      final trip = Trip.fromJson(tripWithFlight());
      final ticket = Attachment(
        id: 'a-1', fileName: 'carta-imbarco.pdf', contentType: 'application/pdf', size: 1000,
        uploadedBy: const PersonRef(userId: 'u-admin', displayName: 'Giulia Bianchi', isMember: true), createdAt: DateTime(2027, 3, 1), journeyLegId: 'jl-2',
      );
      expect(attachmentLinkLabel(trip, ticket), 'Tratta: Volo TP 841 (Hotel Monti – Lisbona)');
    });
  });

  group('programma', () {
    testWidgets('il primo giorno comincia dall’hotel dopo il treno e i mezzi', (tester) async {
      await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true, withJourneys: true));

      expect(find.byKey(const ValueKey('journey-block-j-1')), findsOneWidget);
      expect(find.text('Milano Centrale – Hotel Monti'), findsWidgets);
      expect(find.text('Arrivo dello spostamento'), findsOneWidget);
      expect(find.byKey(const Key('day-starts-after-arrival')), findsOneWidget);
      expect(find.text("Si comincia alle 09:40, dopo l’arrivo"), findsOneWidget);
      // I passi si aprono dal blocco.
      await tester.tap(find.byKey(const ValueKey('journey-block-toggle-j-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('journey-step-jl-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('journey-step-jl-2')), findsOneWidget);
    });

    testWidgets('l’ultimo giorno: tappe troppo lunghe prima dello spostamento, ritrovo e chi parte da casa', (tester) async {
      final trips = FakeTripsRepository(withHotel: true, withJourneys: true);
      final added = (await trips.addStopFromPlace('t-roma', 'd-3', 'p-vaticani')).days.last.stops.single;
      await trips.updateStop('t-roma', added.id, name: added.name, durationMinutes: 420);
      await openRomeTrip(tester, trips: trips);
      await tester.tap(find.text('lun 12 apr'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('day-late-for-transfer')), findsOneWidget);
      final block = find.byKey(const ValueKey('journey-block-j-2'));
      await tester.ensureVisible(block);
      expect(find.descendant(of: block, matching: find.text('Uscire alle 15:15')), findsOneWidget);
      expect(find.descendant(of: block, matching: find.text('Ritrovo alle 16:00')), findsOneWidget);
      expect(find.descendant(of: block, matching: find.text('Anna Verdi parte da casa alle 15:10')), findsOneWidget);
      // La posizione di Anna non si vede: solo "Casa di Anna Verdi".
      await tester.ensureVisible(find.byKey(const ValueKey('journey-block-toggle-j-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-block-toggle-j-2')));
      await tester.pumpAndSettle();
      expect(find.text('Casa di Anna Verdi – Roma Fiumicino'), findsOneWidget);
    });

    testWidgets('trascinando il blocco lo si mette tra le tappe, e di nuovo in fondo', (tester) async {
      final trips = FakeTripsRepository(withHotel: true, withJourneys: true);
      final first = (await trips.addStopFromPlace('t-roma', 'd-3', 'p-vaticani')).days.last.stops.single;
      final second = (await trips.addStopFromPlace('t-roma', 'd-3', 'p-pincio')).days.last.stops.last;
      await openRomeTrip(tester, trips: trips);
      await tester.tap(find.text('lun 12 apr'));
      await tester.pumpAndSettle();

      Future<void> drag(double dy) async {
        final handle = find.byKey(const ValueKey('journey-drag-j-2'));
        await tester.ensureVisible(handle);
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(tester.getCenter(handle));
        await tester.pump(const Duration(milliseconds: 100));
        for (var moved = 0.0; moved.abs() < dy.abs(); moved += dy.sign * 10) {
          await gesture.moveBy(Offset(0, dy.sign * 10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
      }

      double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;

      // Il volo chiude la giornata; trascinato sopra il Pincio va dopo i Musei Vaticani, ed è una scelta.
      expect(top('item-journey-j-2'), greaterThan(top(second.id)));
      await drag(-(top('item-journey-j-2') - top(second.id)) - 20);
      expect(trips.placements, [('j-2', 'd-3', first.id)]);
      expect(top('item-journey-j-2'), lessThan(top(second.id)));
      expect(top('item-journey-j-2'), greaterThan(top(first.id)));

      // Riportato in fondo resta scelto, dopo l'ultima tappa.
      await drag(top(second.id) - top('item-journey-j-2') + 40);
      expect(trips.placements.last, ('j-2', 'd-3', second.id));
      expect(top('item-journey-j-2'), greaterThan(top(second.id)));
    });

    testWidgets('rimette lo spostamento al posto predefinito', (tester) async {
      final trips = FakeTripsRepository(withHotel: true, withJourneys: true);
      await trips.placeJourney('t-roma', 'j-1', dayId: 'd-1', afterStopId: 's-1');
      await openRomeTrip(tester, trips: trips);
      await tester.ensureVisible(find.byKey(const ValueKey('journey-block-menu-j-1')));
      await tester.tap(find.byKey(const ValueKey('journey-block-menu-j-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rimetti al posto predefinito'));
      await tester.pumpAndSettle();
      expect(trips.placements.last, ('j-1', null, null));
    });
  });

  group('editor', () {
    testWidgets('crea uno spostamento con la prima tratta e ne aggiunge un’altra dopo', (tester) async {
      final trips = FakeTripsRepository();
      await openRomeTrip(tester, trips: trips);
      await openJourneys(tester);
      expect(find.text('Ancora nessuno spostamento'), findsOneWidget);

      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      // Sotto i modelli rapidi.
      await tester.scrollUntilVisible(find.byKey(const Key('journey-add-leg')), 100, scrollable: find.ancestor(of: find.byKey(const Key('journey-pass-open')), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-add-leg')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli da dove si parte e dove si arriva.'), findsOneWidget);

      // L'errore si è portato in vista in fondo: si torna ai campi.
      await tester.ensureVisible(find.byKey(const Key('leg-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leg-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Colosseo').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('leg-to')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leg-to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terrazza del Pincio').last);
      await tester.pumpAndSettle();
      // Un biglietto vuole gli orari.
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();
      expect(find.text("Indica l’ora di partenza e di arrivo del biglietto."), findsOneWidget);
      await tester.ensureVisible(find.text('Libera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Libera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('leg-kind-Taxi')));
      await tester.enterText(find.byKey(const Key('leg-duration')), '25');
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();

      final journey = trips.journeys.single;
      final (_, taxi) = journey.legs.single;
      expect((taxi.kind, taxi.from.name, taxi.to.name, taxi.durationMinutes), (JourneyLegKind.taxi, 'Colosseo', 'Terrazza del Pincio', 25));
      expect(find.byKey(ValueKey('leg-card-${journey.legs.single.$1}')), findsOneWidget);

      // Aggiungi dopo: parte da dove arriva il taxi.
      await tester.tap(find.byKey(ValueKey('leg-menu-${journey.legs.single.$1}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aggiungi dopo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sosta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();
      expect(journey.legs.length, 2);
      expect((journey.legs.last.$2.kind, journey.legs.last.$2.from.name), (JourneyLegKind.parkingDrop, 'Terrazza del Pincio'));
    });

    testWidgets('tratta dalla Casa di un altro: partenza, arrivo e mezzo sono bloccati, il resto si cambia', (tester) async {
      final trips = FakeTripsRepository(withJourneys: true);
      await openRomeTrip(tester, trips: trips);
      await openJourneys(tester);
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('journey-step-jl-4')));
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-4')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('leg-home-locked')), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('leg-from'))).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('leg-to'))).onPressed, isNull);
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('leg-kind-Taxi'))).onSelected, isNull);
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();
      expect(trips.legUpdates.single.$2.from.homeUserId, 'u-3');
    });

    testWidgets('modificando una tratta, la versione vista va al server per i conflitti', (tester) async {
      final trips = FakeTripsRepository(withJourneys: true);
      await openRomeTrip(tester, trips: trips);
      await openJourneys(tester);
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('leg-booking')), 'NEW123');
      await tester.tap(find.byKey(const Key('leg-save')));
      await tester.pumpAndSettle();

      final (id, draft, baseVersion) = trips.legUpdates.single;
      expect((id, draft.bookingCode, baseVersion), ('jl-1', 'NEW123', 7));
    });

    testWidgets('chi legge soltanto vede gli spostamenti ma non li cambia', (tester) async {
      await openRomeTrip(tester, size: mobileSize, trips: FakeTripsRepository(role: TripRole.viewer, withJourneys: true));
      await openJourneys(tester);
      expect(find.byKey(const ValueKey('journey-tile-j-2')), findsOneWidget);
      expect(find.byKey(const Key('journey-add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-2')));
      await tester.pumpAndSettle();
      expect(find.text('Modifica spostamento'), findsNothing);
    });

    testWidgets('anticipi del viaggio', (tester) async {
      final trips = FakeTripsRepository(withJourneys: true);
      await openRomeTrip(tester, trips: trips);
      await openJourneys(tester);
      await tester.tap(find.byKey(const Key('journey-defaults')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('defaults-flightAdvance')), '90');
      await tester.tap(find.byKey(const Key('defaults-save')));
      await tester.pumpAndSettle();
      expect(trips.journeyDefaults.flightAdvance, 90);
      expect(trips.journeyDefaults.trainAdvance, 10);
    });
  });

  testWidgets('Casa nell’account: si imposta e si toglie', (tester) async {
    final home = FakeHomeRepository();
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), home: home);
    await tester.tap(find.text('Account').first);
    await tester.pumpAndSettle();
    expect(find.text('Non impostata'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Colosseo').last);
    await tester.pumpAndSettle();
    expect(home.home?.name, 'Colosseo');
    expect(find.byKey(const Key('home-name')), findsOneWidget);
    expect(find.text('Colosseo'), findsWidgets);
    await tester.tap(find.byKey(const Key('home-clear')));
    await tester.pumpAndSettle();
    expect(home.home, isNull);
    expect(find.text('Non impostata'), findsOneWidget);
  });

  testWidgets('"Oggi": i propri passi, quando uscire e le indicazioni per il primo', (tester) async {
    final launcher = FakeNavigationLauncher();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true), overrides: [
      // Le 13:00 del 12 aprile a Roma.
      tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 12, 11)),
      navigationLauncherProvider.overrideWithValue(launcher),
    ]);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('today-journey-j-2'));
    await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).last);
    expect(find.descendant(of: card, matching: find.text('Uscire alle 15:15')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('Prenotazione X7K2PQ')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byKey(const ValueKey('journey-step-jl-4'))), findsNothing);

    await tester.ensureVisible(find.text('Indicazioni per Hotel Monti'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indicazioni per Hotel Monti'));
    await tester.pumpAndSettle();
    expect(launcher.targets, ['Hotel Monti']);
  });
}
