import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

void main() {
  group('liste offline', () {
    Map<String, dynamic> trip() => tripJson()
      ..['members'] = [
        {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
        {'userId': 'u-2', 'email': 'marco@example.com', 'displayName': 'Marco Rossi', 'role': 'Viewer'},
      ];
    const path = '/api/trips/t-1/checklist';

    test('voci nuove, modificate, riordinate ed eliminate anche senza rete', () {
      var edit = applyOffline(trip(), 'POST', path, {'id': 'c-1', 'kind': 'Todo', 'text': ' Prenotare il fado ', 'assigneeUserId': 'u-2', 'dueDate': '2027-05-20'})!;
      edit = applyOffline(edit.trip, 'POST', path, {'id': 'c-2', 'kind': 'Todo', 'text': 'Comprare la Lisboa Card'})!;
      expect(edit.label, 'Nuova voce “Comprare la Lisboa Card”');
      var model = Trip.fromJson(edit.trip);
      expect([for (final i in model.checklistOf(ChecklistKind.todo)) i.text], ['Prenotare il fado', 'Comprare la Lisboa Card']);
      expect((model.checklist.first.assignee!.displayName, model.checklist.first.dueDate), ('Marco Rossi', DateTime(2027, 5, 20)));

      edit = applyOffline(edit.trip, 'PUT', '$path/order', {'kind': 'Todo', 'itemIds': ['c-2', 'c-1']})!;
      expect([for (final i in Trip.fromJson(edit.trip).checklistOf(ChecklistKind.todo)) i.id], ['c-2', 'c-1']);
      // Un ordine che non contiene tutte le voci si lascia al server.
      expect(applyOffline(edit.trip, 'PUT', '$path/order', {'kind': 'Todo', 'itemIds': ['c-2']}), isNull);

      // Spostata nei bagagli: va in fondo e l'altra lista si ricompatta.
      edit = applyOffline(edit.trip, 'PUT', '$path/c-2', {'kind': 'Packing', 'text': 'Lisboa Card', 'perPerson': true})!;
      model = Trip.fromJson(edit.trip);
      expect((model.checklistOf(ChecklistKind.packing).single.perPerson, model.checklistOf(ChecklistKind.todo).single.position), (true, 0));

      edit = applyOffline(edit.trip, 'DELETE', '$path/c-1', null)!;
      expect(edit.label, 'Eliminazione della voce “Prenotare il fado”');
      expect(Trip.fromJson(edit.trip).checklistOf(ChecklistKind.todo), isEmpty);
    });

    test('spunte: per ognuno vale per chi spunta, del gruppo segna chi l’ha fatta', () {
      var edit = applyOffline(trip(), 'POST', path, {'id': 'c-1', 'kind': 'Packing', 'text': 'Documento', 'perPerson': true})!;
      edit = applyOffline(edit.trip, 'POST', path, {'id': 'c-2', 'kind': 'Packing', 'text': 'Adattatore'})!;

      edit = applyOffline(edit.trip, 'PUT', '$path/c-1/done/u-2', null)!;
      edit = applyOffline(edit.trip, 'PUT', '$path/c-1/done/u-2', null)!;
      edit = applyOffline(edit.trip, 'PUT', '$path/c-2/done/u-admin', null)!;
      expect(edit.label, 'Spunta di “Adattatore”');
      var model = Trip.fromJson(edit.trip);
      final document = model.checklist.firstWhere((i) => i.id == 'c-1');
      expect((document.doneFor('u-2'), document.doneFor('u-admin'), document.checkedBy.length), (true, false, 1));
      expect(model.checklist.firstWhere((i) => i.id == 'c-2').doneBy!.displayName, 'Giulia Bianchi');

      edit = applyOffline(edit.trip, 'DELETE', '$path/c-1/done/u-2', null)!;
      model = Trip.fromJson(edit.trip);
      expect(model.checklist.firstWhere((i) => i.id == 'c-1').checkedBy, isEmpty);
    });
  });

  group('schermate', () {
    Future<void> openLists(WidgetTester tester) async {
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
    }

    testWidgets('aggiungere, spuntare e completare una voce', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openLists(tester);
      expect(find.textContaining('Prenotazioni, biglietti'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('checklist-add-Todo')), 'Prenotare il Colosseo');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(trips.checklist.single.text, 'Prenotare il Colosseo');
      expect(find.text('0 di 1'), findsOneWidget);

      await tester.tap(find.byKey(const Key('check-c-new-1')));
      await tester.pumpAndSettle();
      expect(trips.checklist.single.doneBy, 'u-admin');
      expect(find.text('1 di 1'), findsOneWidget);
      expect(find.text('Fatto da Giulia'), findsOneWidget);

      // Dettagli: chi se ne occupa e note.
      await tester.tap(find.text('Prenotare il Colosseo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checklist-assignee')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marco Rossi').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('checklist-notes')), 'Ingresso Arena');
      await tester.tap(find.byKey(const Key('checklist-save')));
      await tester.pumpAndSettle();
      expect((trips.checklist.single.assignee, trips.checklist.single.notes), ('u-2', 'Ingresso Arena'));
      expect(find.text('Se ne occupa Marco'), findsOneWidget);
    });

    testWidgets('bagagli per ognuno: ognuno spunta la propria', (tester) async {
      final trips = FakeTripsRepository(withChecklist: true);
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openLists(tester);
      await tester.tap(find.text('Bagagli'));
      await tester.pumpAndSettle();

      // Giulia ha già il documento, non l'ombrello.
      expect(find.text('Per ognuno: 2 di 3'), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byKey(const Key('check-c-5'))).value, isTrue);
      await tester.tap(find.byKey(const Key('check-c-9')));
      await tester.pumpAndSettle();
      expect(trips.checklist.firstWhere((i) => i.id == 'c-9').checkedBy, ['u-admin']);

      // Una voce del gruppo diventa "per ognuno": le spunte ripartono da zero.
      await tester.tap(find.text('Caricabatterie da auto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checklist-per-person')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('checklist-assignee')), findsNothing);
      await tester.tap(find.byKey(const Key('checklist-save')));
      await tester.pumpAndSettle();
      final charger = trips.checklist.firstWhere((i) => i.id == 'c-7');
      expect((charger.perPerson, charger.doneBy, charger.assignee), (true, null, null));
    });

    testWidgets('in sola lettura si spuntano solo le proprie voci', (tester) async {
      final trips = FakeTripsRepository(withChecklist: true, role: TripRole.viewer);
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openLists(tester);

      expect(find.byKey(const Key('checklist-add-Todo')), findsNothing);
      // Giulia (u-admin) si occupa dei biglietti del treno, non dell'assicurazione.
      expect(tester.widget<Checkbox>(find.byKey(const Key('check-c-2'))).onChanged, isNotNull);
      expect(tester.widget<Checkbox>(find.byKey(const Key('check-c-3'))).onChanged, isNull);
      await tester.tap(find.text('Assicurazione di viaggio'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('checklist-save')), findsNothing);
    });

    testWidgets('trascinando una voce cambia l’ordine', (tester) async {
      final trips = FakeTripsRepository(withChecklist: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openLists(tester);

      final handle = find.descendant(of: find.byKey(const ValueKey('c-3')), matching: find.byIcon(Icons.drag_indicator));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      // A piccoli passi, come un dito: la lista sposta le altre voci durante il trascinamento.
      final step = tester.getSize(find.byKey(const ValueKey('c-2'))).height / 4;
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(Offset(0, -step));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      final todo = [...trips.checklist.where((i) => i.kind == ChecklistKind.todo)]..sort((a, b) => a.position.compareTo(b.position));
      expect(todo.first.id, 'c-3');
    });
  });
}
