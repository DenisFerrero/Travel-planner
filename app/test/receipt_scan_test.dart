import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/trips/application/offline_sync.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/receipts/receipt_reading.dart';
import 'package:travel_planner/features/trips/receipts/receipt_scanner.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Scanner finto: restituisce una lettura salvata (o niente, o un errore) senza fotocamera.
class FakeReceiptScanner implements ReceiptScanner {
  FakeReceiptScanner({this.receipt, this.error});

  final ScannedReceipt? receipt;
  final Object? error;

  @override
  bool get supported => true;

  @override
  Future<ScannedReceipt?> scan() async {
    if (error case final e?) throw e;
    return receipt;
  }
}

/// Repository che rifiuta i caricamenti come farebbe senza rete (o con l'errore indicato).
class FlakyUploadsRepository extends FakeTripsRepository {
  ApiException? uploadError = ApiException('Server non raggiungibile');

  @override
  Future<Trip> uploadAttachment(String tripId, {required List<int> bytes, required String fileName, AttachmentLinks links = AttachmentLinks.none}) async {
    if (uploadError case final e?) throw e;
    return super.uploadAttachment(tripId, bytes: bytes, fileName: fileName, links: links);
  }
}

/// Scontrino della trattoria (10 aprile 2027, prima giornata del viaggio di prova): 64,50 € con carta.
ScannedReceipt trattoriaReceipt([Uint8List? photo]) {
  final json = jsonDecode(File('test/fixtures/receipts/trattoria-carta.json').readAsStringSync()) as Map<String, dynamic>;
  return (bytes: photo ?? Uint8List.fromList([1, 2, 3]), fileName: 'scontrino-20270410-214700.jpg', reading: ReceiptReading.fromJson(json));
}

void main() {
  Future<void> openBudget(WidgetTester tester, {ReceiptScanner? scanner, FakeTripsRepository? trips, OfflineStore? offline, Size size = mobileSize}) async {
    await pumpApp(
      tester,
      size: size,
      storage: FakeTokenStorage('refresh'),
      trips: trips,
      offline: offline,
      overrides: [if (scanner != null) receiptScannerProvider.overrideWithValue(scanner)],
    );
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(findSection('Spese'));
    await tester.pumpAndSettle();
    await tester.tap(findSection('Spese'));
    await tester.pumpAndSettle();
  }

  testWidgets('dallo scontrino: spesa già compilata, divisa tra tutti, con la foto allegata', (tester) async {
    final trips = FakeTripsRepository();
    await openBudget(tester, scanner: FakeReceiptScanner(receipt: trattoriaReceipt()), trips: trips);

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('receipt-panel')), findsOneWidget);
    expect(find.text('Dati letti dallo scontrino: controllali prima di salvare.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('expense-description'))).controller!.text, 'Trattoria da Enzo');
    expect(tester.widget<TextField>(find.byKey(const Key('expense-amount'))).controller!.text, '64,50');
    // Totale confermato dal pagamento con carta; il nome dell'insegna è il più grande in cima.
    expect(find.text('Letto dallo scontrino'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    final expense = trips.expenses.single;
    expect((expense.description, expense.amountCents, expense.currency, expense.category), ('Trattoria da Enzo', 6450, 'EUR', ExpenseCategory.food));
    expect((expense.dayId, expense.splitBetween.length, expense.paidBy.userId), ('d-1', 3, 'u-admin'));
    final photo = trips.attachments.single;
    expect((photo.fileName, photo.expenseId), ('scontrino-20270410-214700.jpg', expense.id));
  });

  testWidgets('la foto si può non allegare; il testo letto si copia per le segnalazioni', (tester) async {
    final trips = FakeTripsRepository();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await openBudget(tester, scanner: FakeReceiptScanner(receipt: trattoriaReceipt()), trips: trips);

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copia il testo letto'));
    await tester.pumpAndSettle();
    expect(ReceiptReading.fromJson(jsonDecode(copied!) as Map<String, dynamic>).lines.first.text, 'TRATTORIA DA ENZO');

    await tester.tap(find.byKey(const Key('receipt-attach')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    expect(trips.expenses, hasLength(1));
    expect(trips.attachments, isEmpty);
  });

  testWidgets('scontrino illeggibile: si apre la spesa vuota con la foto e l\'invito a scrivere l\'importo', (tester) async {
    await openBudget(tester, scanner: FakeReceiptScanner(receipt: (bytes: Uint8List.fromList([1]), fileName: 'scontrino.jpg', reading: const ReceiptReading([]))));

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();

    expect(find.text('Importo non trovato sullo scontrino: inseriscilo a mano.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('expense-amount'))).controller!.text, isEmpty);
  });

  testWidgets('errore dello scanner: messaggio e nessuna spesa', (tester) async {
    await openBudget(tester, scanner: FakeReceiptScanner(error: Exception('fotocamera occupata')));

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();

    expect(find.text('Lo scontrino non si è potuto leggere: inserisci la spesa a mano.'), findsOneWidget);
    expect(find.byKey(const Key('receipt-panel')), findsNothing);
  });

  testWidgets('senza scanner (web, desktop) il pulsante non c\'è', (tester) async {
    await openBudget(tester);
    expect(find.byKey(const Key('add-expense')), findsOneWidget);
    expect(find.byKey(const Key('scan-receipt')), findsNothing);
  });

  testWidgets('senza rete la foto resta sul dispositivo e parte al ritorno della connessione', (tester) async {
    final trips = FlakyUploadsRepository();
    final offline = memoryOfflineStore();
    await openBudget(tester, scanner: FakeReceiptScanner(receipt: trattoriaReceipt()), trips: trips, offline: offline);

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    expect(trips.attachments, isEmpty);
    final queued = (await inFakeTime(tester, offline.pendingUploads)).single;
    expect((queued.fileName, queued.links['expenseId']), ('scontrino-20270410-214700.jpg', trips.expenses.single.id));

    trips.uploadError = null;
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await inFakeTime(tester, () => container.read(offlineSyncProvider.notifier).flush());
    await tester.pumpAndSettle();

    expect(trips.attachments.single.expenseId, trips.expenses.single.id);
    expect(await inFakeTime(tester, offline.pendingUploads), isEmpty);
  });

  testWidgets('foto rifiutata dal server (spesa eliminata nel frattempo): si scarta e si segnala', (tester) async {
    final trips = FlakyUploadsRepository()..uploadError = ApiException('Spesa non trovata', statusCode: 404);
    final offline = memoryOfflineStore();
    await openBudget(tester, scanner: FakeReceiptScanner(receipt: trattoriaReceipt()), trips: trips, offline: offline);

    await tester.tap(find.byKey(const Key('scan-receipt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    expect(await inFakeTime(tester, offline.pendingUploads), isEmpty);
    expect(find.textContaining('Foto dello scontrino “scontrino-20270410-214700.jpg”'), findsOneWidget);
    expect(find.text('Spesa non trovata'), findsOneWidget);
  });
}
