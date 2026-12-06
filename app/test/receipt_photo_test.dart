import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/trips/application/offline_sync.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/receipts/receipt_camera.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Fotocamera finta: restituisce una foto (o niente, o un errore) senza fotocamera.
class FakeReceiptCamera implements ReceiptCamera {
  FakeReceiptCamera({this.photo, this.error});

  ReceiptPhoto? photo;
  final Object? error;

  @override
  bool get supported => true;

  /// Nomi chiesti alla fotocamera, in ordine.
  final names = <String>[];

  @override
  Future<ReceiptPhoto?> take({String name = 'scontrino'}) async {
    names.add(name);
    if (error case final e?) throw e;
    return photo;
  }
}

/// Repository che rifiuta i caricamenti come farebbe senza rete (o con l'errore indicato).
class FlakyUploadsRepository extends FakeTripsRepository {
  ApiException? uploadError = ApiException('Server non raggiungibile');

  /// Il server salva il file ma la risposta si perde (rete caduta subito dopo).
  bool loseResponse = false;

  @override
  Future<Trip> uploadAttachment(String tripId, {required List<int> bytes, required String fileName, AttachmentLinks links = AttachmentLinks.none, String? id}) async {
    if (uploadError case final e?) throw e;
    final trip = await super.uploadAttachment(tripId, bytes: bytes, fileName: fileName, links: links, id: id);
    if (loseResponse) throw ApiException('Server non raggiungibile');
    return trip;
  }
}

/// Foto di uno scontrino della sera del 10 aprile 2027.
ReceiptPhoto receiptPhoto([Uint8List? bytes]) => (bytes: bytes ?? Uint8List.fromList([1, 2, 3]), fileName: 'scontrino-20270410-214700.jpg');

void main() {
  Future<void> openBudget(WidgetTester tester, {ReceiptCamera? camera, FakeTripsRepository? trips, OfflineStore? offline, Size size = mobileSize}) async {
    await pumpApp(
      tester,
      size: size,
      storage: FakeTokenStorage('refresh'),
      trips: trips,
      offline: offline,
      overrides: [if (camera != null) receiptCameraProvider.overrideWithValue(camera)],
    );
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(findSection('Spese'));
    await tester.pumpAndSettle();
    await tester.tap(findSection('Spese'));
    await tester.pumpAndSettle();
  }

  Future<void> fillIn(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('expense-description')), 'Trattoria da Enzo');
    await tester.enterText(find.byKey(const Key('expense-amount')), '64,50');
    await tester.pumpAndSettle();
  }

  testWidgets('dallo scontrino: spesa vuota da scrivere, divisa tra tutti, con la foto allegata', (tester) async {
    final trips = FakeTripsRepository();
    await openBudget(tester, camera: FakeReceiptCamera(photo: receiptPhoto()), trips: trips);

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('receipt-panel')), findsOneWidget);
    // Niente lettura del testo: importo e descrizione si scrivono a mano.
    expect(tester.widget<TextField>(find.byKey(const Key('expense-description'))).controller!.text, isEmpty);
    expect(tester.widget<TextField>(find.byKey(const Key('expense-amount'))).controller!.text, isEmpty);

    await fillIn(tester);
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    final expense = trips.expenses.single;
    expect((expense.description, expense.amountCents, expense.currency, expense.category), ('Trattoria da Enzo', 6450, 'EUR', ExpenseCategory.food));
    expect((expense.splitBetween.length, expense.paidBy.userId), (3, 'u-admin'));
    final photo = trips.attachments.single;
    expect((photo.fileName, photo.expenseId), ('scontrino-20270410-214700.jpg', expense.id));
  });

  testWidgets('la foto si può non allegare', (tester) async {
    final trips = FakeTripsRepository();
    await openBudget(tester, camera: FakeReceiptCamera(photo: receiptPhoto()), trips: trips);

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receipt-attach')));
    await tester.pumpAndSettle();
    await fillIn(tester);
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    expect(trips.expenses, hasLength(1));
    expect(trips.attachments, isEmpty);
  });

  testWidgets('foto annullata: nessuna spesa', (tester) async {
    await openBudget(tester, camera: FakeReceiptCamera());

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('receipt-panel')), findsNothing);
    expect(find.byKey(const Key('save-expense')), findsNothing);
  });

  testWidgets('errore della fotocamera: messaggio e nessuna spesa', (tester) async {
    await openBudget(tester, camera: FakeReceiptCamera(error: Exception('fotocamera occupata')));

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();

    expect(find.text('Non è stato possibile scattare la foto: inserisci la spesa a mano.'), findsOneWidget);
    expect(find.byKey(const Key('receipt-panel')), findsNothing);
  });

  testWidgets('senza fotocamera (web, desktop) il pulsante non c\'è', (tester) async {
    await openBudget(tester);
    expect(find.byKey(const Key('add-expense')), findsOneWidget);
    expect(find.byKey(const Key('receipt-photo')), findsNothing);
  });

  testWidgets('senza rete la foto resta sul dispositivo e parte al ritorno della connessione', (tester) async {
    final trips = FlakyUploadsRepository();
    final offline = memoryOfflineStore();
    await openBudget(tester, camera: FakeReceiptCamera(photo: receiptPhoto()), trips: trips, offline: offline);

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();
    await fillIn(tester);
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

  testWidgets('risposta persa dopo il caricamento: al nuovo tentativo lo scontrino non si duplica', (tester) async {
    final trips = FlakyUploadsRepository()
      ..uploadError = null
      ..loseResponse = true;
    final offline = memoryOfflineStore();
    await openBudget(tester, camera: FakeReceiptCamera(photo: receiptPhoto()), trips: trips, offline: offline);

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();
    await fillIn(tester);
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    // Il server l'ha salvato, ma per l'app è come senza rete: resta in coda.
    expect(trips.attachments, hasLength(1));
    final queued = (await inFakeTime(tester, offline.pendingUploads)).single;
    expect(queued.uploadId, trips.attachments.single.id);

    trips.loseResponse = false;
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await inFakeTime(tester, () => container.read(offlineSyncProvider.notifier).flush());
    await tester.pumpAndSettle();

    expect(trips.attachments, hasLength(1));
    expect(await inFakeTime(tester, offline.pendingUploads), isEmpty);
  });

  testWidgets('foto rifiutata dal server (spesa eliminata nel frattempo): si scarta e si segnala', (tester) async {
    final trips = FlakyUploadsRepository()..uploadError = ApiException('Spesa non trovata', statusCode: 404);
    final offline = memoryOfflineStore();
    await openBudget(tester, camera: FakeReceiptCamera(photo: receiptPhoto()), trips: trips, offline: offline);

    await tester.tap(find.byKey(const Key('receipt-photo')));
    await tester.pumpAndSettle();
    await fillIn(tester);
    await tester.tap(find.byKey(const Key('save-expense')));
    await tester.pumpAndSettle();

    expect(await inFakeTime(tester, offline.pendingUploads), isEmpty);
    expect(find.textContaining('Foto dello scontrino “scontrino-20270410-214700.jpg”'), findsOneWidget);
    expect(find.text('Spesa non trovata'), findsOneWidget);
  });
}
