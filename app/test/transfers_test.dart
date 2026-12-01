import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/trips/application/navigation.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';
import 'today_test.dart' show FakeNavigationLauncher;
import 'trip_planning_test.dart' show openRomeTrip;

/// Viaggio del server finto con un volo Roma – Lisbona (18:00 – 19:35 locali) che parte dalla giornata.
Map<String, dynamic> tripWithFlight() {
  final trip = tripJson();
  trip['transfers'] = [
    {
      'id': 'tr-1', 'kind': 'Flight',
      'from': {'name': 'Roma Fiumicino', 'latitude': 41.8003, 'longitude': 12.2389, 'address': null},
      'to': {'name': 'Lisbona', 'latitude': 38.7742, 'longitude': -9.1342, 'address': null},
      'departureDate': '2027-04-10', 'departureTime': '18:00', 'departureTimeZone': 'Europe/Rome',
      'arrivalDate': '2027-04-10', 'arrivalTime': '19:35', 'arrivalTimeZone': 'Europe/Lisbon',
      'departureAt': '2027-04-10T18:00:00+02:00', 'arrivalAt': '2027-04-10T19:35:00+01:00', 'durationMinutes': 155,
      'checkInMinutes': 120, 'exitMinutes': 30, 'carrier': 'TAP', 'number': 'TP 841', 'bookingCode': 'X7K2PQ', 'seats': null, 'notes': null,
      'passengerIds': <String>[],
    },
  ];
  final day = (trip['days'] as List).first as Map<String, dynamic>;
  day['transfers'] = [
    {'transferId': 'tr-1', 'arrival': false, 'departureMinute': 1080, 'arrivalMinute': 1175},
  ];
  day['latestEndMinute'] = 960;
  return trip;
}

Map<String, dynamic> flightBody(Map<String, dynamic> trip, {String departureTime = '18:00', String? bookingCode = 'Y9Z', List<String> passengers = const []}) {
  final t = (trip['transfers'] as List).first as Map<String, dynamic>;
  return {
    'kind': t['kind'], 'from': t['from'], 'to': t['to'],
    'departureDate': t['departureDate'], 'departureTime': departureTime, 'arrivalDate': t['arrivalDate'], 'arrivalTime': t['arrivalTime'],
    'carrier': 'TAP Air Portugal', 'number': 'TP 841', 'bookingCode': bookingCode, 'seats': '12A', 'notes': null, 'passengerIds': passengers,
  };
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('modello e calcoli', () {
    test('la giornata parte dopo l’arrivo di uno spostamento, anche offline', () {
      final trip = tripJson();
      final day = (trip['days'] as List).first as Map<String, dynamic>;
      // Treno che arriva alle 9:50: la giornata, pensata dalle 9:00, comincia dalla stazione.
      day['earliestStartMinute'] = 590;
      reschedule(day);
      expect(stopsOf(trip)[0]['arrivalMinute'], 600);
      expect(TripDay.fromJson(day).startMinute, 590);
      expect(TripDay.fromJson(day).startMinuteChosen, 540);
    });

    test('il volo dura le ore reali anche se i fusi sono diversi', () {
      final transfer = Trip.fromJson(tripWithFlight()).transfers.single;
      expect(transfer.durationMinutes, 155);
      expect(transfer.crossesTimeZones, isTrue);
      expect(transfer.departureOffset, const Duration(hours: 2));
      expect(transfer.title, 'Volo TP 841');
    });

    test('in ritardo per il volo se la giornata finisce dopo l’ora consigliata', () {
      final trip = tripWithFlight();
      final day = (trip['days'] as List).first as Map<String, dynamic>;
      day['end'] = <String, dynamic>{...day['end'] as Map<String, dynamic>, 'transferId': 'tr-1', 'minute': 1000};
      expect(TripDay.fromJson(day).lateForTransfer, 40);
      day['latestEndMinute'] = 1020;
      expect(TripDay.fromJson(day).lateForTransfer, 0);
    });

    test('offline si cambiano i dettagli dello spostamento, non luoghi e orari', () {
      final edit = applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/transfers/tr-1', flightBody(tripWithFlight(), passengers: ['u-admin']))!;
      final transfer = (edit.trip['transfers'] as List).first;
      expect((transfer['carrier'], transfer['bookingCode'], transfer['seats']), ('TAP Air Portugal', 'Y9Z', '12A'));
      // L'unica partecipante: come sul server, tutti = nessuno indicato.
      expect(transfer['passengerIds'], isEmpty);
      expect(edit.label, 'Spostamento Roma Fiumicino – Lisbona modificato');

      expect(applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/transfers/tr-1', flightBody(tripWithFlight(), departureTime: '17:00')), isNull);
      expect(applyOffline(tripWithFlight(), 'PUT', '/api/trips/t-1/transfers/tr-1', flightBody(tripWithFlight(), passengers: ['u-x'])), isNull);
      expect(applyOffline(tripWithFlight(), 'POST', '/api/trips/t-1/transfers', flightBody(tripWithFlight())), isNull);
      expect(applyOffline(tripWithFlight(), 'DELETE', '/api/trips/t-1/transfers/tr-1', null), isNull);
    });

    test('offline l’ora d’inizio non può cambiare il ruolo di uno spostamento della giornata', () {
      PatchBody body(String startTime) => {'title': 'Roma antica', 'startTime': startTime, 'defaultMode': 'Walk', 'start': {'kind': 'Auto'}, 'end': {'kind': 'Auto'}};
      expect(applyOffline(tripWithFlight(), 'PATCH', '/api/trips/t-1/days/d-1', body('08:30')), isNotNull);
      // Con l'inizio alle 19 il volo delle 18 aprirebbe la giornata invece di chiuderla: serve il server.
      expect(applyOffline(tripWithFlight(), 'PATCH', '/api/trips/t-1/days/d-1', body('19:00')), isNull);
    });

    test('promemoria per essere all’aeroporto in tempo, nel fuso della partenza', () {
      final trip = Trip.fromJson(tripWithFlight());
      final reminders = computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30);
      final flight = reminders.singleWhere((r) => r.title.contains('Fiumicino'));
      // Partenza alle 18:00 di Roma (16:00 UTC), due ore per i controlli, mezz'ora di preavviso.
      expect(flight.at.toUtc(), DateTime.utc(2027, 4, 10, 13, 30));
      expect(flight.title, 'Tra 30 min bisogna essere a Roma Fiumicino');
      expect(flight.body, 'Volo TP 841: partenza alle 18:00');
    });

    test('il promemoria dello spostamento arriva solo a chi viaggia', () {
      final json = tripWithFlight();
      ((json['transfers'] as List).single as Map<String, dynamic>)['passengerIds'] = ['u-anna'];
      final trip = Trip.fromJson(json);
      bool hasFlight(String? userId) => computeReminders([trip], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: userId)
          .any((r) => r.title.contains('Fiumicino'));
      expect(hasFlight('u-anna'), isTrue);
      expect(hasFlight('u-marco'), isFalse);
      // Senza passeggeri indicati viaggiano tutti.
      expect(computeReminders([Trip.fromJson(tripWithFlight())], now: DateTime.utc(2027, 4, 10, 6), leadMinutes: 30, userId: 'u-marco')
          .any((r) => r.title.contains('Fiumicino')), isTrue);
    });

    test('un documento collegato allo spostamento lo nomina', () {
      final trip = Trip.fromJson(tripWithFlight());
      final ticket = Attachment(
        id: 'a-1', fileName: 'carta-imbarco.pdf', contentType: 'application/pdf', size: 1000,
        uploadedBy: const PersonRef(userId: 'u-admin', displayName: 'Giulia Bianchi', isMember: true), createdAt: DateTime(2027, 3, 1), transferId: 'tr-1',
      );
      expect(attachmentLinkLabel(trip, ticket), 'Spostamento: Volo TP 841');
    });
  });

  group('programma', () {
    testWidgets('il primo giorno comincia alla stazione d’arrivo del treno', (tester) async {
      await openRomeTrip(tester, trips: FakeTripsRepository(withHotel: true, withTransfers: true));

      expect(find.byKey(const ValueKey('transfer-row-tr-1')), findsOneWidget);
      expect(find.text('Si arriva · Treno FR 9515'), findsOneWidget);
      expect(find.text('Luogo dello spostamento'), findsOneWidget);
      expect(find.byKey(const Key('day-starts-after-arrival')), findsOneWidget);
      expect(find.text("Si comincia alle 09:20, dopo l'arrivo"), findsOneWidget);
      // Nella colonna delle giornate, sotto i pernottamenti.
      expect(find.text('Volo TP 841'), findsOneWidget);
    });

    testWidgets('l’ultimo giorno finisce all’aeroporto e avvisa se si arriva tardi', (tester) async {
      final trips = FakeTripsRepository(withHotel: true, withTransfers: true);
      await trips.updateTransfer('t-roma', 'tr-2', TransferDraft(
        kind: TransferKind.flight, number: 'TP 841', from: sampleFlight.from, to: sampleFlight.to,
        departureDate: DateTime(2027, 4, 12), departureTime: '10:00', arrivalDate: DateTime(2027, 4, 12), arrivalTime: '11:35',
      ));
      await openRomeTrip(tester, trips: trips);
      await tester.tap(find.text('lun 12 apr'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('day-end-row')), findsOneWidget);
      expect(find.text('Essere lì entro le 08:00'), findsOneWidget);
      expect(find.byKey(const Key('day-late-for-transfer')), findsOneWidget);
    });

    testWidgets('aggiunge uno spostamento scegliendo i luoghi', (tester) async {
      final trips = FakeTripsRepository();
      await openRomeTrip(tester, trips: trips);
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      expect(find.text('Ancora nessuno spostamento'), findsOneWidget);

      await tester.tap(find.byKey(const Key('transfer-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli da dove si parte e dove si arriva.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('transfer-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Colosseo').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer-to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terrazza del Pincio').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bus'));
      await tester.enterText(find.byKey(const Key('transfer-number')), 'Linea 51');
      await tester.tap(find.byKey(const Key('transfer-save')));
      await tester.pumpAndSettle();

      final transfer = trips.transfers.single;
      expect((transfer.kind, transfer.from.name, transfer.to.name, transfer.number), (TransferKind.bus, 'Colosseo', 'Terrazza del Pincio', 'Linea 51'));
      expect(find.text('Bus Linea 51'), findsWidgets);
      expect(find.text('Colosseo – Terrazza del Pincio'), findsWidgets);
    });

    testWidgets('chi legge soltanto vede gli spostamenti ma non li cambia', (tester) async {
      await openRomeTrip(tester, size: mobileSize, trips: FakeTripsRepository(role: TripRole.viewer, withTransfers: true));
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      expect(find.text('Volo TP 841'), findsOneWidget);
      expect(find.byKey(const Key('transfer-add')), findsNothing);
      await tester.tap(find.text('Volo TP 841'));
      await tester.pumpAndSettle();
      expect(find.text('Modifica spostamento'), findsNothing);
    });

    testWidgets('modificando, la versione vista va al server per i conflitti', (tester) async {
      final trips = FakeTripsRepository(withTransfers: true);
      await openRomeTrip(tester, trips: trips);
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Treno FR 9515').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('transfer-booking')), 'NEW123');
      await tester.tap(find.byKey(const Key('transfer-save')));
      await tester.pumpAndSettle();

      final (id, draft, baseVersion) = trips.transferUpdates.single;
      expect((id, draft.bookingCode, baseVersion), ('tr-1', 'NEW123', 7));
    });
  });

  testWidgets('"Oggi": il volo con l’ora in cui essere all’aeroporto e le indicazioni', (tester) async {
    final launcher = FakeNavigationLauncher();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withTransfers: true), overrides: [
      // Le 13:00 del 12 aprile a Roma.
      tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 12, 11)),
      navigationLauncherProvider.overrideWithValue(launcher),
    ]);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('today-transfer-tr-2'));
    await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).last);
    expect(find.descendant(of: card, matching: find.text('Partenza alle 18:00')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Essere lì entro le 16:00')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('Prenotazione X7K2PQ')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Viaggiano: Giulia Bianchi, Marco Rossi')), findsOneWidget);

    await tester.ensureVisible(find.text('Indicazioni per Roma Fiumicino'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indicazioni per Roma Fiumicino'));
    await tester.pumpAndSettle();
    expect(launcher.targets, ['Roma Fiumicino']);
  });
}

typedef PatchBody = Map<String, dynamic>;
