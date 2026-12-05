import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/trip_form_dialog.dart';

import 'fake_server.dart';

/// Viaggio di tre giorni a Roma: tappe il primo, niente il secondo, il terzo con titolo, diario, una spesa, un
/// documento, un pernottamento e un volo.
Trip _trip() {
  final json = tripJson()..['endDate'] = '2027-04-12';
  final first = (json['days'] as List).single as Map<String, dynamic>;
  Map<String, dynamic> day(String id, String date, {String? title}) => {
        ...first, 'id': id, 'date': date, 'title': title, 'stops': <dynamic>[], 'start': null, 'end': null,
      };
  const me = {'userId': 'u-admin', 'displayName': 'Giulia Bianchi'};
  json['days'] = [first, day('d-2', '2027-04-11'), day('d-3', '2027-04-12', title: 'Ultimo giorno')];
  json['diary'] = [
    {'id': 'e-1', 'dayId': 'd-3', 'author': me, 'text': 'Tramonto', 'createdAt': '2027-04-12T18:00:00Z', 'updatedAt': '2027-04-12T18:00:00Z'},
  ];
  json['expenses'] = [
    {
      'id': 'x-1', 'description': 'Gelato', 'category': 'Food', 'amount': 4, 'currency': 'EUR', 'exchangeRate': 1, 'amountInTripCurrency': 4,
      'paidBy': me, 'splitBetween': [me], 'dayId': 'd-3', 'createdAt': '2027-04-12T16:00:00Z',
    },
  ];
  json['attachments'] = [
    {'id': 'a-1', 'fileName': 'biglietto.pdf', 'contentType': 'application/pdf', 'size': 10, 'dayId': 'd-3', 'uploadedBy': me, 'createdAt': '2027-04-01T10:00:00Z'},
  ];
  json['lodgings'] = [
    {'id': 'l-1', 'name': 'Hotel Monti', 'latitude': 41.89, 'longitude': 12.49, 'checkIn': '2027-04-10', 'nights': 2, 'checkOut': '2027-04-12'},
    {'id': 'l-2', 'name': 'Ostello', 'latitude': 41.9, 'longitude': 12.5, 'checkIn': '2027-04-12', 'nights': 1, 'checkOut': '2027-04-13'},
  ];
  return Trip.fromJson(json);
}

void main() {
  test('accorciando il viaggio si vede cosa hanno le giornate tolte', () {
    final trip = _trip();

    // Un giorno in meno alla fine: la terza giornata, con diario, titolo e pernottamento; spesa e documento restano.
    final last = RemovedDays.of(trip, DateTime(2027, 4, 10), DateTime(2027, 4, 11));
    expect(last.days.map((d) => d.id), ['d-3']);
    expect((last.hasStops, last.diary, last.notes, last.lodgings, last.transfers), (false, 1, true, 1, 0));
    expect((last.expenses, last.documents, last.proposals), (1, 1, 0));
    expect((last.hasLosses, last.hasUnlinked, last.hasContent), (true, true, true));

    // Spostato avanti di un giorno e accorciato a due: le giornate si spostano insieme, si toglie la terza.
    final moved = RemovedDays.of(trip, DateTime(2027, 4, 11), DateTime(2027, 4, 12));
    expect(moved.days.map((d) => d.id), ['d-3']);

    // Con le tappe decide il server (vanno spostate prima); una giornata vuota si toglie senza chiedere.
    Trip twoDays({required bool stops}) {
      final json = tripJson()..['endDate'] = '2027-04-11';
      final first = (json['days'] as List).single as Map<String, dynamic>;
      json['days'] = [first, {...first, 'id': 'd-2', 'date': '2027-04-11', 'title': null, if (!stops) 'stops': <dynamic>[]}];
      return Trip.fromJson(json);
    }
    expect(RemovedDays.of(twoDays(stops: true), DateTime(2027, 4, 10), DateTime(2027, 4, 10)).hasStops, isTrue);
    final empty = RemovedDays.of(twoDays(stops: false), DateTime(2027, 4, 10), DateTime(2027, 4, 10));
    expect((empty.days.length, empty.hasStops, empty.hasContent), (1, false, false));

    // Allungare non toglie niente.
    expect(RemovedDays.of(trip, DateTime(2027, 4, 10), DateTime(2027, 4, 14)).days, isEmpty);
  });

  test('il cambio dell’ora non sposta le giornate tolte', () {
    // 28 marzo 2027: in Italia la notte dura un'ora in meno.
    final json = tripJson()
      ..['startDate'] = '2027-03-27'
      ..['endDate'] = '2027-03-29';
    final first = (json['days'] as List).single as Map<String, dynamic>;
    json['days'] = [
      for (final (i, date) in ['2027-03-27', '2027-03-28', '2027-03-29'].indexed)
        {...first, 'id': 'd-$i', 'date': date, 'title': null, 'stops': <dynamic>[], 'start': null, 'end': null},
    ];
    final removed = RemovedDays.of(Trip.fromJson(json), DateTime(2027, 3, 27), DateTime(2027, 3, 28));
    expect(removed.days.map((d) => d.id), ['d-2']);
  });
}
