import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/features/trips/data/airports.dart';
import 'package:travel_planner/features/trips/data/boarding_pass.dart';
import 'package:travel_planner/features/trips/data/journey_models.dart';

/// File .pkpass con questo pass.json.
Uint8List pkpass(Object json, {String name = 'pass.json'}) =>
    Uint8List.fromList(ZipEncoder().encode(Archive()..addFile(ArchiveFile.string(name, json is String ? json : jsonEncode(json)))));

/// Codice a barre BCBP: ogni tratta "PNR da a compagnia volo giorno posto", con dati facoltativi di lunghezza [extra].
String bcbp(List<(String, String, String, String, String, int, String)> legs, {int extra = 0}) =>
    'M${legs.length}${'ROSSI/ANNA'.padRight(20)}E${[
      for (final (booking, from, to, carrier, flight, day, seat) in legs)
        '${booking.padRight(7)}$from$to${carrier.padRight(3)}${flight.padLeft(4, '0').padRight(5)}${'$day'.padLeft(3, '0')}Y${seat.padLeft(4, '0')}0025 1'
            '${extra.toRadixString(16).toUpperCase().padLeft(2, '0')}${'X' * extra}',
    ].join()}';

Map<String, dynamic> flightPass({Map<String, dynamic>? semantics, String? barcode, String? relevantDate, Map<String, dynamic>? field}) => {
      'organizationName': 'Ryanair',
      'semantics': ?semantics,
      if (barcode != null) 'barcodes': [{'message': barcode, 'format': 'PKBarcodeFormatAztec'}],
      'relevantDate': ?relevantDate,
      'boardingPass': {
        'transitType': 'PKTransitTypeAir',
        'primaryFields': [{'key': 'x', 'label': 'PARTENZA', 'value': '23:59', 'semantics': ?field}],
      },
    };

void main() {
  final airports = parseAirports(File('assets/airports.json').readAsStringSync());
  final near = DateTime(2027, 4, 10);
  List<BoardingPassLeg> read(Object json, {DateTime? around}) => readBoardingPass(pkpass(json), airports, near: around ?? near);

  test('dati strutturati: orari nel fuso di ciascun aeroporto', () {
    final leg = read(flightPass(
      semantics: {
        'airlineCode': 'TP', 'flightNumber': 841, 'departureAirportCode': 'FCO', 'destinationAirportCode': 'LIS', 'confirmationNumber': 'ABC123',
        'departureTerminal': '3', 'seats': [{'seatRow': '12', 'seatNumber': 'A'}, {'seatNumber': '12B'}], 'transitProvider': 'TAP Air Portugal',
        'originalDepartureDate': '2027-04-10T08:00Z',
      },
      field: {'originalArrivalDate': '2027-04-10T13:05+02:00'},
    )).single;
    expect((leg.departureDate, leg.departureTime, leg.departureUncertain), (DateTime(2027, 4, 10), '10:00', false));
    expect((leg.arrivalDate, leg.arrivalTime), (DateTime(2027, 4, 10), '12:05'));
    expect((leg.number, leg.bookingCode, leg.seats, leg.terminal, leg.carrier), ('TP 841', 'ABC123', '12A, 12B', '3', 'TAP Air Portugal'));
    expect(leg.from!.name, contains('(FCO)'));
    expect(leg.to!.timeZone, 'Europe/Lisbon');
  });

  test('solo il codice a barre: volo, giorno, posto e prenotazione, senza orari', () {
    final leg = read(flightPass(barcode: bcbp([('EABC123', 'TRN', 'LIS', 'FR', '9515', 100, '1A')]))).single;
    expect((leg.fromCode, leg.toCode, leg.number, leg.seats, leg.bookingCode), ('TRN', 'LIS', 'FR 9515', '1A', 'EABC123'));
    expect((leg.departureDate, leg.departureTime, leg.arrivalTime), (DateTime(2027, 4, 10), null, null));
  });

  test('esempio pubblico IATA', () {
    final leg = parseBcbp('M1DESMARAIS/LUC       EABC123 YULFRAAC 0834 326J001A0025 100').single;
    expect((leg.from, leg.to, leg.carrier, leg.flight, leg.day, leg.seat, leg.booking), ('YUL', 'FRA', 'AC', '834', 326, '1A', 'ABC123'));
  });

  test('relevantDate è un’ora da controllare, e vale solo se è dello stesso giorno', () {
    final code = bcbp([('ABC123', 'TRN', 'LIS', 'FR', '9515', 100, '1A')]);
    final same = read(flightPass(barcode: code, relevantDate: '2027-04-10T10:30:00+02:00')).single;
    expect((same.departureTime, same.departureUncertain), ('10:30', true));
    final eve = read(flightPass(barcode: code, relevantDate: '2027-04-09T10:30:00+02:00')).single;
    expect((eve.departureDate, eve.departureTime), (DateTime(2027, 4, 10), null));
  });

  test('l’anno del codice a barre è quello più vicino al viaggio', () {
    DateTime? day(int n, DateTime around) => read(flightPass(barcode: bcbp([('ABC123', 'TRN', 'LIS', 'FR', '1', n, '1A')])), around: around).single.departureDate;
    expect(day(2, DateTime(2026, 12, 30)), DateTime(2027, 1, 2));
    expect(day(364, DateTime(2027, 1, 2)), DateTime(2026, 12, 30));
    expect(day(366, DateTime(2027, 6, 1)), DateTime(2028, 12, 31));
  });

  test('più tratte: i dati strutturati vanno a quella che descrivono', () {
    final legs = read(flightPass(
      barcode: bcbp([('ABC123', 'TRN', 'FCO', 'AZ', '1424', 100, '3C'), ('ABC123', 'FCO', 'LIS', 'TP', '841', 100, '12A')], extra: 26),
      semantics: {'departureAirportCode': 'FCO', 'originalDepartureDate': '2027-04-10T10:00+02:00'},
    ));
    expect([for (final l in legs) (l.fromCode, l.toCode, l.number, l.departureTime)], [('TRN', 'FCO', 'AZ 1424', null), ('FCO', 'LIS', 'TP 841', '10:00')]);
  });

  test('treno: solo con la posizione delle stazioni', () {
    final pass = {
      'organizationName': 'Ferrovie',
      'semantics': {
        'departureStationName': 'Torino Porta Nuova', 'departureLocation': {'latitude': 45.0625, 'longitude': 7.6785}, 'departureLocationTimeZone': 'Europe/Rome',
        'destinationStationName': 'Roma Termini', 'originalDepartureDate': '2027-04-10T06:00Z', 'vehicleNumber': '9515',
      },
      'boardingPass': {'transitType': 'PKTransitTypeTrain'},
    };
    final leg = read(pass).single;
    expect((leg.kind, leg.from?.name, leg.to, leg.departureTime, leg.number), (JourneyLegKind.train, 'Torino Porta Nuova', null, '08:00', '9515'));
  });

  test('file che non sono carte d’imbarco', () {
    Matcher fails(BoardingPassError error) => throwsA(isA<BoardingPassException>().having((e) => e.error, 'error', error));
    expect(() => readBoardingPass([1, 2, 3], airports, near: near), fails(BoardingPassError.unreadable));
    expect(() => readBoardingPass(pkpass({}, name: 'altro.json'), airports, near: near), fails(BoardingPassError.unreadable));
    expect(() => read('non è json'), fails(BoardingPassError.unreadable));
    expect(() => read('[]'), fails(BoardingPassError.unreadable));
    expect(() => read({'eventTicket': {}}), fails(BoardingPassError.notBoardingPass));
    // Un pass.json enorme, anche se compresso è minuscolo.
    expect(() => read('{"boardingPass":{},"x":"${'a' * (2 * 1024 * 1024)}"}'), fails(BoardingPassError.unreadable));
    final good = pkpass(flightPass());
    expect(() => readBoardingPass(good.sublist(0, good.length ~/ 2), airports, near: near), fails(BoardingPassError.unreadable));
  });

  test('valori di tipo inatteso non fermano la lettura', () {
    final leg = read({'semantics': {'seats': 'x', 'flightNumber': [], 'departureLocation': 3}, 'barcodes': 'x', 'relevantDate': 12, 'boardingPass': <String, dynamic>{}}).single;
    expect((leg.from, leg.number, leg.departureDate), (null, null, null));
  });

  group('completare un biglietto', () {
    final pass = read(flightPass(barcode: bcbp([('ABC123', 'FCO', 'LIS', 'TP', '841', 100, '12A')]))).single;
    JourneyLeg leg(Map<String, dynamic> more) => JourneyLeg.fromJson({
          'id': 'l1', 'kind': 'Flight', 'needsTimes': true,
          'from': {'name': 'Fiumicino', 'latitude': 41.8, 'longitude': 12.25}, 'to': {'name': 'Lisbona', 'latitude': 38.77, 'longitude': -9.13}, ...more,
        });
    JourneyLegDraft draft({String? departure, String? arrival, String seats = '12A'}) => JourneyLegDraft(
        kind: JourneyLegKind.flight, from: pass.from!, to: pass.to!, number: 'TP 841', bookingCode: 'ABC123', seats: seats,
        departureDate: DateTime(2027, 4, 10), departureTime: departure, arrivalDate: DateTime(2027, 4, 10), arrivalTime: arrival);

    test('si propone quello giusto', () {
      expect(pass.hasNumber('tp0841'), isTrue);
      expect(pass.hasNumber('TP 842'), isFalse);
      expect(matchingTicket([leg({'id': 'altro', 'number': 'TP 842'}), leg({'number': 'TP841'})], pass)?.id, 'l1');
      expect(matchingTicket([leg({'number': 'TP 841', 'departureDate': '2027-04-11'})], pass), isNull);
      expect(matchingTicket([leg({})], pass)?.id, 'l1');
      // Il ritorno, da Lisbona a Roma, non è questo volo; due da completare non si indovinano.
      expect(matchingTicket([leg({'from': {'name': 'Lisbona', 'latitude': 38.77, 'longitude': -9.13}})], pass), isNull);
      expect(matchingTicket([leg({}), leg({'id': 'l2'})], pass), isNull);
    });

    test('riempie i campi vuoti e aggiunge il posto', () {
      final result = completeTicket(leg({'seats': '12B', 'number': 'TP841'}), draft(departure: '10:00', arrival: '12:05'));
      expect(result.conflicts, 0);
      expect((result.draft.departureTime, result.draft.bookingCode, result.draft.seats, result.draft.number), ('10:00', 'ABC123', '12B, 12A', 'TP841'));
      expect(result.draft.from.name, 'Fiumicino');
    });

    test('un valore diverso già scritto cambia solo se lo si chiede', () {
      final old = leg({'bookingCode': 'ZZZ999', 'departureDate': '2027-04-10', 'departureTime': '09:00', 'arrivalDate': '2027-04-10', 'arrivalTime': '11:00'});
      final read = draft(departure: '10:00', arrival: '12:05');
      final kept = completeTicket(old, read);
      expect((kept.conflicts, kept.draft.bookingCode, kept.draft.departureTime), (2, 'ZZZ999', '09:00'));
      final replaced = completeTicket(old, read, replace: true);
      expect((replaced.draft.bookingCode, replaced.draft.departureTime), ('ABC123', '10:00'));
      // Senza l'arrivo gli orari già scritti restano.
      expect(completeTicket(old, draft(departure: '10:00'), replace: true).draft.departureTime, '09:00');
    });
  });
}
