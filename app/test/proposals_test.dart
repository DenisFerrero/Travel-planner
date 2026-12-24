import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_client.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/core/offline/offline_store.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

void main() {
  Map<String, dynamic> trip() => tripJson()
    ..['members'] = [
      {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
      {'userId': 'u-2', 'email': 'marco@example.com', 'displayName': 'Marco Rossi', 'role': 'Viewer'},
    ];
  const path = '/api/trips/t-1/proposals';
  Map<String, dynamic> newProposal({bool multiple = false}) => {
        'id': 'pr-1',
        'question': ' Dove ceniamo? ',
        'createdByUserId': 'u-2',
        'dayId': 'd-1',
        'deadline': '2027-04-09',
        'multipleChoice': multiple,
        'options': [
          {'id': 'o-1', 'text': 'Da Enzo', 'latitude': 41.8888, 'longitude': 12.4772, 'address': 'Via dei Vascellari 29', 'category': 'Restaurant'},
          {'id': 'o-2', 'text': 'Pizza in hotel', 'note': ' Economica '},
        ],
      };

  group('modello', () {
    test('più votate, voti di ognuno, votanti e scadenza', () {
      var edit = applyOffline(trip(), 'POST', path, newProposal(multiple: true))!;
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-1', 'o-2']})!;
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-2', {'optionIds': ['o-1']})!;
      final proposal = Trip.fromJson(edit.trip).proposals.single;
      expect([for (final o in proposal.leading) o.id], ['o-1']);
      expect(proposal.votesOf('u-admin'), ['o-1', 'o-2']);
      expect(proposal.voters, 2);
      expect(proposal.options.first.isPlace, isTrue);
      expect(proposal.options.last.note, 'Economica');

      expect(proposal.expiredOn(DateTime(2027, 4, 9, 23)), isFalse, reason: 'si vota fino a tutto il giorno di scadenza');
      expect(proposal.expiredOn(DateTime(2027, 4, 10)), isTrue);

      // Parità: più opzioni in testa, la scelta è di chi chiude.
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-1']})!;
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-2', {'optionIds': ['o-2']})!;
      expect(Trip.fromJson(edit.trip).proposals.single.leading.length, 2);
    });

    test('i voti di chi è uscito dal viaggio non contano', () {
      PersonRef person(String id, {bool isMember = true}) => PersonRef(userId: id, displayName: id, isMember: isMember);
      final proposal = Proposal(id: 'pr', question: '?', createdBy: person('a'), createdAt: DateTime(2027), options: [
        ProposalOption(id: 'o-1', text: 'Uno', createdBy: person('a'), votes: [person('x', isMember: false), person('y', isMember: false)]),
        ProposalOption(id: 'o-2', text: 'Due', createdBy: person('a'), votes: [person('a')]),
      ]);
      expect(proposal.voters, 1);
      expect([for (final o in proposal.leading) o.id], ['o-2']);
    });
  });

  group('proposte offline', () {
    test('nuova proposta, opzioni e voti anche senza rete', () {
      var edit = applyOffline(trip(), 'POST', path, newProposal())!;
      expect(edit.label, 'Nuova proposta “Dove ceniamo?”');
      var proposal = Trip.fromJson(edit.trip).proposals.single;
      expect((proposal.question, proposal.createdBy.displayName, proposal.options.length), ('Dove ceniamo?', 'Marco Rossi', 2));

      // Senza chi la crea o con meno di due opzioni la decide il server.
      expect(applyOffline(trip(), 'POST', path, {...newProposal(), 'createdByUserId': null}), isNull);
      expect(applyOffline(trip(), 'POST', path, {...newProposal(), 'options': [newProposal()['options'][0]]}), isNull);

      edit = applyOffline(edit.trip, 'POST', '$path/pr-1/options', {'id': 'o-3', 'text': 'Roscioli', 'createdByUserId': 'u-admin'})!;
      expect(edit.label, 'Nuova opzione “Roscioli”');
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-3']})!;
      expect(edit.label, 'Voto su “Dove ceniamo?”');
      // Voto singolo: un secondo voto sostituisce il primo, due insieme no.
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-1']})!;
      expect(applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-1', 'o-2']}), isNull);
      proposal = Trip.fromJson(edit.trip).proposals.single;
      expect(proposal.votesOf('u-admin'), ['o-1']);
      expect(proposal.options.last.votes, isEmpty);

      edit = applyOffline(edit.trip, 'DELETE', '$path/pr-1/options/o-3', null)!;
      expect(edit.label, "Eliminazione dell'opzione “Roscioli”");
      // Restano almeno due opzioni.
      expect(applyOffline(edit.trip, 'DELETE', '$path/pr-1/options/o-2', null), isNull);
    });

    test('chiusura, riapertura, modifica ed eliminazione; la tappa vuole la rete', () {
      var edit = applyOffline(trip(), 'POST', path, newProposal(multiple: true))!;
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-2', {'optionIds': ['o-1', 'o-2']})!;
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-admin', {'optionIds': ['o-1']})!;

      // Passando al voto singolo resta il primo voto di ognuno, come sul server.
      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1', {'question': 'Dove ceniamo sabato?', 'dayId': 'd-1', 'deadline': null, 'multipleChoice': false})!;
      var proposal = Trip.fromJson(edit.trip).proposals.single;
      expect((proposal.question, proposal.deadline), ('Dove ceniamo sabato?', null));
      expect(proposal.votesOf('u-2'), ['o-1']);

      edit = applyOffline(edit.trip, 'PUT', '$path/pr-1/close', {'optionId': 'o-1'})!;
      expect(edit.label, 'Chiusura della proposta “Dove ceniamo sabato?”');
      proposal = Trip.fromJson(edit.trip).proposals.single;
      expect((proposal.isOpen, proposal.winnerOption?.text), (false, 'Da Enzo'));
      // Chiusa non si vota più, né si aggiungono opzioni.
      expect(applyOffline(edit.trip, 'PUT', '$path/pr-1/votes/u-2', {'optionIds': ['o-2']}), isNull);
      expect(applyOffline(edit.trip, 'POST', '$path/pr-1/options', {'id': 'o-9', 'text': 'Altro', 'createdByUserId': 'u-2'}), isNull);
      expect(applyOffline(edit.trip, 'POST', '$path/pr-1/stop', {'dayId': null}), isNull);

      edit = applyOffline(edit.trip, 'DELETE', '$path/pr-1/close', null)!;
      expect(Trip.fromJson(edit.trip).proposals.single.isOpen, isTrue);
      edit = applyOffline(edit.trip, 'DELETE', '$path/pr-1', null)!;
      expect(edit.label, 'Eliminazione della proposta “Dove ceniamo sabato?”');
      expect(Trip.fromJson(edit.trip).proposals, isEmpty);
    });

    test('dal client: il voto senza rete si vede subito, va in coda e parte al ritorno della rete', () async {
      final server = FakeServer();
      final store = memoryOfflineStore();
      final container = ProviderContainer(overrides: [
        offlineStoreProvider.overrideWithValue(store),
        serverProbeProvider.overrideWithValue(() async => server.online),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
      ]);
      addTearDown(container.dispose);
      container.read(apiClientProvider).httpClientAdapter = server;
      final trips = TripsRepository(container.read(apiClientProvider));
      server.handle = (_) => (200, trip());
      await trips.get('t-1');
      server.online = false;

      final created = await trips.createProposal('t-1', ProposalDraft(question: 'Dove ceniamo?', author: 'u-admin', options: const [
        ProposalOptionDraft(id: 'o-1', text: 'Da Enzo', author: 'u-admin'),
        ProposalOptionDraft(id: 'o-2', text: 'Roscioli', author: 'u-admin'),
      ]));
      final id = created.proposals.single.id;
      final voted = await trips.voteProposal('t-1', id, 'u-admin', ['o-2']);
      expect(voted.proposals.single.votesOf('u-admin'), ['o-2']);
      expect([for (final p in await store.pending()) p.label], ['Nuova proposta “Dove ceniamo?”', 'Voto su “Dove ceniamo?”']);
      // Trasformare la scelta in tappa richiede la rete.
      expect(() => trips.addProposalStop('t-1', id), throwsA(anything));
    });
  });

  group('schermate', () {
    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
    }

    Future<void> openProposals(WidgetTester tester) async {
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Proposte'));
      await tester.pumpAndSettle();
    }

    testWidgets('nuova proposta con due opzioni e voto', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openProposals(tester);
      expect(find.text('Nessuna proposta'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-proposal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('proposal-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scrivi la domanda.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('proposal-question')), 'Dove ceniamo sabato?');
      await tester.enterText(find.byKey(const Key('proposal-option-0')), 'Da Enzo al 29');
      await tester.tap(find.byKey(const Key('proposal-save')));
      await tester.pumpAndSettle();
      expect(find.text('Servono almeno due opzioni.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('proposal-option-1')), 'Roscioli');
      await tester.tap(find.byKey(const Key('proposal-save')));
      await tester.pumpAndSettle();

      final proposal = trips.proposals.single;
      expect((proposal['question'], (proposal['options'] as List).length, proposal['multipleChoice']), ('Dove ceniamo sabato?', 2, false));
      expect(find.text('Dove ceniamo sabato?'), findsOneWidget);

      final roscioli = (proposal['options'] as List)[1]['id'] as String;
      await tapVisible(tester, find.byKey(Key('vote-$roscioli')));
      await tester.pumpAndSettle();
      expect(((proposal['options'] as List)[1]['votes'] as List).single['userId'], 'u-admin');
      expect(find.text('1 voto'), findsOneWidget);
      // Toccata di nuovo, il voto si toglie.
      await tapVisible(tester, find.byKey(Key('vote-$roscioli')));
      await tester.pumpAndSettle();
      expect(find.text('1 voto'), findsNothing);
    });

    testWidgets('aggiungere un’opzione, chiudere con la più votata e aggiungerla come tappa', (tester) async {
      final trips = FakeTripsRepository(withProposals: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openProposals(tester);
      expect(find.text('Proposte (2)'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('add-option-pr-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('option-text')), 'Trattoria Monti');
      await tester.enterText(find.byKey(const Key('option-note')), 'Chiude alle 22');
      await tester.pump();
      await tester.tap(find.byKey(const Key('option-save')));
      await tester.pumpAndSettle();
      expect((trips.proposals.first['options'] as List).last['note'], 'Chiude alle 22');

      await tapVisible(tester, find.byKey(const Key('close-proposal-pr-1')));
      await tester.pumpAndSettle();
      // La più votata è già scelta.
      expect(tester.widget<RadioListTile<String>>(find.byKey(const Key('close-option-o-1'))).value, 'o-1');
      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();
      expect(trips.proposals.first['winner'], 'o-1');
      expect(find.text('Proposte (1)'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('proposal-stop-pr-1')));
      await tester.pumpAndSettle();
      expect(trips.proposals.first['stopId'], isNotNull);
      expect(find.textContaining('“Da Enzo al 29” aggiunta al'), findsOneWidget);
      expect(find.byKey(const Key('proposal-stop-pr-1')), findsNothing);
      expect(find.text('Nel programma'), findsOneWidget);
    });

    testWidgets('a parità chi chiude sceglie; la scelta senza giornata chiede il giorno', (tester) async {
      final trips = FakeTripsRepository(withProposals: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openProposals(tester);

      await tapVisible(tester, find.byKey(const Key('close-proposal-pr-2')));
      await tester.pumpAndSettle();
      expect(find.text('Parità: scegli tu tra le più votate.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('close-confirm'))).onPressed, isNull);
      await tapVisible(tester, find.byKey(const Key('close-option-o-5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();
      expect(trips.proposals[1]['winner'], 'o-5');

      // Riaperta torna da votare; senza giornata, la tappa chiede dove metterla.
      trips.proposals[1]['dayId'] = null;
      await tester.tap(find.byKey(const Key('proposal-menu-pr-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riapri'));
      await tester.pumpAndSettle();
      expect(trips.proposals[1]['winner'], isNull);
      await tapVisible(tester, find.byKey(const Key('close-proposal-pr-2')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('close-option-o-4')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('close-confirm')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('proposal-stop-pr-2')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('pick-day-d-3')));
      await tester.pumpAndSettle();
      expect(trips.proposals[1]['dayId'], 'd-3');
    });

    testWidgets('in sola lettura si vota e si propone, ma non si chiude né si aggiunge la tappa', (tester) async {
      final trips = FakeTripsRepository(role: TripRole.viewer, withProposals: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openProposals(tester);

      expect(find.byKey(const Key('add-proposal')), findsOneWidget);
      expect(find.byKey(const Key('add-option-pr-1')), findsOneWidget);
      expect(find.byKey(const Key('close-proposal-pr-1')), findsNothing, reason: 'creata da un altro');
      expect(find.byKey(const Key('close-proposal-pr-2')), findsOneWidget, reason: 'creata da chi è collegato');
      expect(find.byKey(const Key('proposal-stop-pr-3')), findsNothing);

      await tapVisible(tester, find.byKey(const Key('vote-o-1')));
      await tester.pumpAndSettle();
      final votes = [for (final v in (trips.proposals.first['options'] as List).first['votes'] as List) v['userId']];
      expect(votes, contains('u-admin'));
      expect((trips.proposals.first['options'] as List)[1]['votes'], isEmpty, reason: 'voto singolo: quello di prima si sposta');
    });

    testWidgets('nel programma l’avviso delle proposte della giornata apre la sezione', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withProposals: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      expect(find.text('1 proposta da votare per questa giornata'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('proposals-banner')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-proposal')), findsOneWidget);
      expect(find.text('Cosa vediamo domenica pomeriggio?'), findsOneWidget);
    });
  });
}
