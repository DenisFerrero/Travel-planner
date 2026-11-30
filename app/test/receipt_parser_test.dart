import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/features/trips/data/budget_models.dart';
import 'package:travel_planner/features/trips/receipts/receipt_parser.dart';
import 'package:travel_planner/features/trips/receipts/receipt_reading.dart';

/// Una riga per ogni pezzo di testo: (testo, sinistra, alto). Altezza 28 px, 14 px per carattere.
ReceiptReading _reading(List<(String, double, double)> pieces) => ReceiptReading([
      for (final (text, left, top) in pieces) ReceiptLine(text, left: left, top: top, right: left + text.length * 14, bottom: top + 28),
    ]);

void main() {
  // Letture salvate in test/fixtures/receipts: testo e posizioni come li restituisce il riconoscimento del testo,
  // con i valori attesi. Le letture di scontrini veri ("Copia lettura" nell'app di debug) si aggiungono lì.
  group('letture di esempio', () {
    final files = Directory('test/fixtures/receipts').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    test('ci sono letture da controllare', () => expect(files, isNotEmpty));

    for (final file in files) {
      test(file.uri.pathSegments.last, () {
        final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final expected = json['expected'] as Map<String, dynamic>;
        final draft = parseReceipt(ReceiptReading.fromJson(json));

        expect(draft.totalCents, expected['totalCents'], reason: 'totale');
        expect(draft.totalConfidence.name, expected['totalConfidence'], reason: 'affidabilità del totale');
        expect(draft.merchant, expected['merchant'], reason: 'esercizio');
        expect(draft.merchantConfidence.name, expected['merchantConfidence'], reason: 'affidabilità dell\'esercizio');
        expect(draft.currency, expected['currency'], reason: 'valuta');
        expect(draft.date?.toIso8601String().substring(0, 10), expected['date'], reason: 'data');
        expect(draft.category?.name, expected['category'], reason: 'categoria');
      });
    }
  });

  test('lettura vuota: nessun campo', () {
    final draft = parseReceipt(const ReceiptReading([]));
    expect(draft.isEmpty, isTrue);
  });

  test('importi all\'inglese con separatore delle migliaia', () {
    final draft = parseReceipt(_reading([
      ('GRAND HOTEL', 0, 0),
      ('ROOM 2 NIGHTS', 0, 40),
      ('1,180.00', 300, 41),
      ('CITY TAX', 0, 80),
      ('54.50', 300, 80),
      ('GRAND TOTAL', 0, 120),
      ('1,234.50', 300, 121),
      ('VISA', 0, 160),
      ('1,234.50', 300, 160),
    ]));
    expect(draft.totalCents, 123450);
    expect(draft.totalConfidence, Confidence.high);
    expect(draft.category, ExpenseCategory.lodging);
  });

  test('la voce del totale non basta se c\'è un importo più grande non spiegato', () {
    final draft = parseReceipt(_reading([
      ('NEGOZIO', 0, 0),
      ('TOTALE', 0, 40),
      ('12,00', 300, 40),
      ('ALTRO', 0, 80),
      ('99,00', 300, 80),
    ]));
    expect(draft.totalCents, 1200);
    expect(draft.totalConfidence, Confidence.medium);
  });

  test('errori tipici del riconoscimento: la O al posto dello zero', () {
    final draft = parseReceipt(_reading([
      ('TOTALE COMPLESSIVO', 0, 0),
      ('23,5O', 300, 0),
    ]));
    expect(draft.totalCents, 2350);
  });

  test('data con il mese prima del giorno solo se il giorno non può essere un mese', () {
    final draft = parseReceipt(_reading([
      ('STORE', 0, 0),
      ('DATE 04/25/2027', 0, 40),
    ]));
    expect(draft.date, DateTime(2027, 4, 25));
  });

  test('la lettura si salva e si rilegge in JSON', () {
    final reading = _reading([('TOTALE', 10, 20), ('5,00', 300, 21)]);
    final copy = ReceiptReading.fromJson(jsonDecode(jsonEncode(reading.toJson())) as Map<String, dynamic>);
    expect(copy.lines.map((l) => (l.text, l.left, l.top, l.right, l.bottom)), reading.lines.map((l) => (l.text, l.left, l.top, l.right, l.bottom)));
  });
}
