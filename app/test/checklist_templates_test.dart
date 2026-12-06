import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/trips/data/checklist_templates.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

void main() {
  group('liste modello', () {
    Map<String, dynamic> trip() => tripJson()
      ..['members'] = [
        {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
      ]
      ..['checklist'] = [
        {'id': 'c-1', 'kind': 'Packing', 'text': 'Scarponi', 'position': 0, 'perPerson': false, 'checkedBy': []},
      ];

    const mountain = ChecklistTemplate(id: 'tpl-1', name: 'Montagna', items: [
      ChecklistTemplateItem(kind: ChecklistKind.todo, text: 'Prenotare il rifugio', dueDaysBefore: 30),
      ChecklistTemplateItem(kind: ChecklistKind.todo, text: 'Ritirare le chiavi', dueDaysBefore: -1),
      ChecklistTemplateItem(kind: ChecklistKind.packing, text: ' SCARPONI '),
      ChecklistTemplateItem(kind: ChecklistKind.packing, text: 'Documento', perPerson: true),
    ]);

    test('si aggiungono solo le voci che mancano, con la scadenza contata dalla partenza', () {
      final drafts = mountain.missingIn(Trip.fromJson(trip()));
      expect([for (final d in drafts) d.text], ['Prenotare il rifugio', 'Ritirare le chiavi', 'Documento']);
      // Il viaggio parte il 10 aprile 2027.
      expect([for (final d in drafts) d.dueDate], [DateTime(2027, 3, 11), DateTime(2027, 4, 11), null]);
      expect(drafts.last.toJson()['perPerson'], isTrue);
    });

    test('dalle voci del viaggio: niente incaricati, scadenza in giorni prima della partenza', () {
      final model = Trip.fromJson(trip()..['checklist'] = [
            {'id': 'c-2', 'kind': 'Todo', 'text': 'Biglietti', 'position': 0, 'dueDate': '2027-04-03', 'assignee': {'userId': 'u-admin', 'displayName': 'Giulia'}},
          ]);
      final item = ChecklistTemplateItem.fromTripItem(model.checklist.single, model.startDate);
      expect(item.toJson(), {'kind': 'Todo', 'text': 'Biglietti', 'notes': null, 'perPerson': false, 'dueDaysBefore': 7});
    });

    test('offline: le voci si aggiungono al viaggio salvato, senza doppioni', () {
      const path = '/api/trips/t-1/checklist/batch';
      final body = {
        'items': [
          {'id': 'n-1', 'kind': 'Todo', 'text': 'Prenotare il rifugio', 'dueDate': '2027-03-11'},
          {'id': 'n-2', 'kind': 'Packing', 'text': 'scarponi'},
          {'id': 'n-3', 'kind': 'Packing', 'text': 'Documento', 'perPerson': true},
        ],
      };
      var edit = applyOffline(trip(), 'POST', path, body)!;
      expect(edit.label, '2 voci da una lista modello');
      var model = Trip.fromJson(edit.trip);
      expect([for (final i in model.checklistOf(ChecklistKind.packing)) (i.text, i.position)], [('Scarponi', 0), ('Documento', 1)]);
      expect(model.checklistOf(ChecklistKind.todo).single.dueDate, DateTime(2027, 3, 11));

      // La coda può inviare di nuovo la stessa richiesta.
      edit = applyOffline(edit.trip, 'POST', path, body)!;
      expect(Trip.fromJson(edit.trip).checklist, hasLength(3));
    });
  });

  group('schermate', () {
    Future<void> openLists(WidgetTester tester) async {
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
    }

    testWidgets('con un tocco le voci di una lista modello entrano nel viaggio', (tester) async {
      final trips = FakeTripsRepository(withChecklist: true);
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips, templates: FakeChecklistTemplatesRepository(sample: true));
      await openLists(tester);

      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usa una lista modello'));
      await tester.pumpAndSettle();
      expect(find.text('1 cosa da fare, 2 voci nei bagagli'), findsOneWidget);

      await tester.tap(find.text('Montagna'));
      await tester.pumpAndSettle();
      // Il documento d'identità c'era già.
      expect([for (final d in trips.batches.single) d.text], ['Prenotare il rifugio', 'Scarponi']);
      expect(trips.batches.single.first.dueDate, DateTime(2027, 3, 11));
      expect(find.text('Aggiunte 2 voci da “Montagna”'), findsOneWidget);
      expect(find.byKey(const Key('checklist-progress-Todo')), findsOneWidget);
      expect(find.textContaining(' di 5'), findsOneWidget);

      // Applicata di nuovo non aggiunge nulla.
      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usa una lista modello'));
      await tester.pumpAndSettle();
      expect(find.text('1 cosa da fare, 2 voci nei bagagli, già tutte nelle liste'), findsOneWidget);
      await tester.tap(find.text('Montagna'));
      await tester.pumpAndSettle();
      expect(trips.batches, hasLength(1));
      expect(find.text('Le voci di “Montagna” sono già tutte nelle liste.'), findsOneWidget);
    });

    testWidgets('un viaggio senza liste propone la lista modello', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips, templates: FakeChecklistTemplatesRepository(sample: true));
      await openLists(tester);

      await tester.tap(find.byKey(const Key('checklist-use-template-Packing')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekend in città'));
      await tester.pumpAndSettle();
      expect(trips.checklist.map((i) => i.text), ['Scarpe comode', 'Caricabatterie portatile']);
    });

    testWidgets('le liste del viaggio si salvano come lista modello, o ne sostituiscono una', (tester) async {
      final templates = FakeChecklistTemplatesRepository(sample: true);
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withChecklist: true), templates: templates);
      await openLists(tester);

      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salva come lista modello'));
      await tester.pumpAndSettle();
      expect(find.text('4 cose da fare'), findsOneWidget);
      expect(find.text('5 voci nei bagagli'), findsOneWidget);

      // Solo i bagagli, con un nome nuovo.
      await tester.tap(find.byKey(const Key('template-kind-Todo')));
      await tester.enterText(find.byKey(const Key('template-name')), 'Città d’arte');
      await tester.tap(find.byKey(const Key('template-save')));
      await tester.pumpAndSettle();
      expect(templates.calls, ['create Città d’arte']);
      final saved = templates.templates.firstWhere((t) => t.name == 'Città d’arte');
      expect((saved.countOf(ChecklistKind.todo), saved.countOf(ChecklistKind.packing)), (0, 5));
      expect(find.text('Lista modello “Città d’arte” salvata'), findsOneWidget);

      // Lo stesso nome di una lista che c'è già: la si sostituisce.
      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salva come lista modello'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('template-name')), 'montagna');
      await tester.pumpAndSettle();
      expect(find.text('Hai già una lista modello con questo nome: sarà sostituita.'), findsOneWidget);
      await tester.tap(find.text('Sostituisci'));
      await tester.pumpAndSettle();
      expect(templates.calls.last, 'update montagna');
      final replaced = templates.templates.firstWhere((t) => t.id == 'tpl-1');
      expect(replaced.items.where((i) => i.kind == ChecklistKind.todo).map((i) => i.text), contains('Comprare i biglietti del treno'));
    });

    testWidgets('dalla pagina Account si crea, si modifica e si elimina una lista modello', (tester) async {
      final templates = FakeChecklistTemplatesRepository(sample: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), templates: templates);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      expect(find.text('Montagna'), findsOneWidget);

      await tester.tap(find.byKey(const Key('template-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('template-editor-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scrivi il nome della lista modello.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('template-editor-name')), 'Volo con bagaglio a mano');
      await tester.tap(find.byKey(const Key('template-add-Todo')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('template-item-text')), 'Fare il check-in');
      await tester.enterText(find.byKey(const Key('template-item-days')), '400');
      await tester.tap(find.byKey(const Key('template-item-save')));
      await tester.pumpAndSettle();
      expect(find.text('Indica un numero di giorni da -60 a 365.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('template-item-days')), '1');
      await tester.tap(find.byKey(const Key('template-item-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scadenza 1 giorno prima della partenza'), findsOneWidget);

      await tester.tap(find.byKey(const Key('template-add-Packing')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('template-item-text')), 'Liquidi nella busta da 1 litro');
      await tester.tap(find.byKey(const Key('template-item-per-person')));
      await tester.tap(find.byKey(const Key('template-item-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('template-editor-save')));
      await tester.pumpAndSettle();

      final flight = templates.templates.firstWhere((t) => t.name == 'Volo con bagaglio a mano');
      expect([for (final i in flight.items) i.toJson()], [
        {'kind': 'Todo', 'text': 'Fare il check-in', 'notes': null, 'perPerson': false, 'dueDaysBefore': 1},
        {'kind': 'Packing', 'text': 'Liquidi nella busta da 1 litro', 'notes': null, 'perPerson': true, 'dueDaysBefore': null},
      ]);
      expect(find.text('1 cosa da fare, 1 voce nei bagagli'), findsOneWidget);

      // Eliminata, dopo la conferma.
      await tester.tap(find.descendant(of: find.byKey(const Key('template-tpl-2')), matching: find.byIcon(Icons.delete_outline)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elimina'));
      await tester.pumpAndSettle();
      expect(templates.calls.last, 'delete tpl-2');
      expect(find.text('Weekend in città'), findsNothing);
    });
  });
}
