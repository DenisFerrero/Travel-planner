import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/formatting.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/trips/application/budget.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/budget_view.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

/// Scelta file, apertura e condivisione di link finte.
class FakeDocumentsPlatform extends DocumentsPlatform {
  FakeDocumentsPlatform(this.file, {this.canShare = false});

  final PickedFile? file;
  final opened = <Uri>[];
  final shared = <(String, String?)>[];

  @override
  final bool canShare;

  @override
  Future<bool> share(String text, {String? subject}) async {
    shared.add((text, subject));
    return true;
  }

  @override
  Future<PickedFile?> pick() async => file;

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return true;
  }
}

PersonRef _p(String id) => PersonRef(userId: id, displayName: id);

void main() {
  group('conti', () {
    test('le parti uguali tornano al centesimo, i centesimi avanzati sempre agli stessi', () {
      final parts = BudgetSummary.splitEvenly(1000, [_p('c'), _p('a'), _p('b')]);
      expect([for (final (p, c) in parts) (p.userId, c)], [('a', 334), ('b', 333), ('c', 333)]);
      expect(BudgetSummary.splitEvenly(500, const []), isEmpty);
    });

    test('M20: divisione per quote o importi, sempre al centesimo', () {
      final people = [_p('anna'), _p('bruno'), _p('carla')];
      List<int> parts(int cents, List<double>? weights) => [for (final (_, c) in BudgetSummary.splitWeighted(cents, people, weights)) c];

      // Cena da 120: Anna conta doppio.
      expect(parts(12000, [2, 1, 1]), [6000, 3000, 3000]);
      // Importi nella stessa valuta: esattamente quelli scritti.
      expect(parts(12000, [55, 35, 30]), [5500, 3500, 3000]);
      // Quote con decimali e centesimi avanzati: tornano al totale, il centesimo va a chi ha il resto più grande.
      expect(parts(1000, [1, 1, 0.5]), [400, 400, 200]);
      expect(parts(1001, [1, 1, 1]), [334, 334, 333]);
      // Importi in un'altra valuta (30 + 20 CHF a 1,05 = 52,50 €): in proporzione.
      expect(parts(5250, [30, 20, 0]), [3150, 2100, 0]);
      // Senza pesi validi, parti uguali come prima.
      expect(parts(1000, null), [334, 333, 333]);
      expect(parts(1000, [0, 0, 0]), [334, 333, 333]);
    });

    test('importi grandi (VND, IDR): nessun traboccamento, nemmeno nel browser (2^53)', () {
      final people = [_p('00000000-0000-0000-0000-00000000000a'), _p('00000000-0000-0000-0000-00000000000b')];
      List<int> parts(int cents, List<double> weights) => [for (final (_, c) in BudgetSummary.splitWeighted(cents, people, weights)) c];
      // 10 milioni di VND divisi per importi: il prodotto centesimi × pesi supera 2^53 (sul web si perdono cifre).
      expect(parts(1000000000, [6000000, 4000000]), [600000000, 400000000]);
      expect(parts(1000000001, [6000000, 4000000]), [600000001, 400000000]);
      // Stesso caso del server (BalanceTests.LargeAmounts_DoNotOverflow): oltre i 64 bit.
      expect(parts(17000000000000, [6000000, 4000000]), [10200000000000, 6800000000000]);
    });

    test('il cambio nel campo ha tutte le cifre, mai in notazione esponenziale', () {
      expect(formatRate(0.000058399446), '0,000058399446');
      expect(formatRate(0.000000584), '0,000000584');
      expect(formatRate(1.063829787), '1,063829787');
      expect(formatRate(17123.45), '17123,45');
      expect(formatRate(1), '1');
    });

    test('riepilogo del viaggio di prova: totale, categorie, saldi e pagamenti per pareggiare', () async {
      final trip = await FakeTripsRepository(withBudget: true).get('t-roma');
      final summary = BudgetSummary.of(trip);

      expect(summary.totalCents, 87705);
      expect(summary.byCategory.first, (ExpenseCategory.lodging, 54000));
      expect(summary.people.fold(0, (sum, b) => sum + b.balanceCents), 0);
      expect([for (final s in summary.settlements) (s.from.userId, s.to.userId, s.cents)], [('u-3', 'u-admin', 14696), ('u-2', 'u-admin', 14628)]);
    });

    test('senza rete l\'importo convertito si arrotonda come sul server', () {
      double converted(double amount, double rate) => ((applyOffline(tripJson(), 'POST', '/api/trips/t-1/expenses', {
            'id': 'e-1', 'description': 'X', 'category': 'Food', 'amount': amount, 'currency': 'USD', 'exchangeRate': rate,
            'paidByUserId': 'u-admin', 'splitBetween': ['u-admin'],
          })!.trip['expenses'] as List).last as Map)['amountInTripCurrency'] as double;
      expect(converted(1, 1.005), 1.01);
      expect(converted(100, 0.00015), 0.02);
      expect(converted(12000000, 0.0000531), 637.2);
      expect(converted(10.99, 1.1765), 12.93);
    });

    test('modificando una spesa il suo giorno non si perde', () {
      final draft = ExpenseDraft(description: 'X', category: ExpenseCategory.food, amountCents: 100, currency: 'EUR', paidByUserId: 'a',
          splitBetween: const ['a'], date: DateTime(2027, 4, 9));
      expect(draft.toJson()['date'], '2027-04-09');
    });

    test('i rimborsi pareggiano i saldi ma non cambiano il totale speso', () async {
      final trips = FakeTripsRepository(withBudget: true);
      for (final s in BudgetSummary.of(await trips.get('t-roma')).settlements) {
        await trips.createExpense('t-roma', ExpenseDraft(
          description: 'Rimborso', category: ExpenseCategory.settlement, amountCents: s.cents, currency: 'EUR',
          paidByUserId: s.from.userId, splitBetween: [s.to.userId],
        ));
      }
      final summary = BudgetSummary.of(await trips.get('t-roma'));
      expect(summary.totalCents, 87705);
      expect(summary.byCategory.any((c) => c.$1 == ExpenseCategory.settlement), isFalse);
      expect(summary.settlements, isEmpty);
      expect(summary.people.every((p) => p.balanceCents == 0), isTrue);
      expect((summary.reimbursements.length, summary.closed), (2, true));
    });

    test('C-170: i rimborsi non cambiano pagato e quota, si vedono a parte', () async {
      // I numeri del collaudo: 142,50 in due (71,25 a testa), admin anticipa 112,50 e Bea 30, poi Bea rimborsa 10 e 31,25.
      Map<String, dynamic> expense(String id, ExpenseCategory category, int cents, String payer, List<String> split) => {
            'id': id, 'description': id, 'category': category.apiName, 'amount': cents / 100, 'currency': 'EUR', 'exchangeRate': 1,
            'amountInTripCurrency': cents / 100, 'paidBy': {'userId': payer, 'displayName': payer},
            'splitBetween': [for (final u in split) {'userId': u, 'displayName': u}], 'date': '2026-12-02',
          };
      Trip trip(List<Map<String, dynamic>> expenses) => Trip.fromJson(tripJson()
        ..['members'] = [
          {'userId': 'admin', 'email': 'a@example.com', 'displayName': 'admin', 'role': 'Owner'},
          {'userId': 'bea', 'email': 'b@example.com', 'displayName': 'Bea', 'role': 'Editor'},
        ]
        ..['expenses'] = expenses);
      final spending = [
        expense('cena', ExpenseCategory.food, 6000, 'admin', ['admin', 'bea']),
        expense('treno', ExpenseCategory.transport, 5250, 'admin', ['admin', 'bea']),
        expense('museo', ExpenseCategory.tickets, 3000, 'bea', ['admin', 'bea']),
        expense('r1', ExpenseCategory.settlement, 1000, 'bea', ['admin']),
      ];
      var summary = BudgetSummary.of(trip(spending));
      String row(String id) {
        final b = summary.people.firstWhere((p) => p.person.userId == id);
        return '${b.paidCents} ${b.shareCents} ${b.givenCents} ${b.receivedCents} ${b.balanceCents}';
      }

      expect((row('admin'), row('bea')), ('11250 7125 0 1000 3125', '3000 7125 1000 0 -3125'));
      expect(summary.people.fold(0, (sum, b) => sum + b.shareCents), summary.totalCents);
      expect([for (final s in summary.settlements) (s.from.userId, s.to.userId, s.cents)], [('bea', 'admin', 3125)]);

      summary = BudgetSummary.of(trip([...spending, expense('r2', ExpenseCategory.settlement, 3125, 'bea', ['admin'])]));
      expect((row('admin'), row('bea')), ('11250 7125 0 4125 0', '3000 7125 4125 0 0'));
      expect(summary.closed, isTrue);
    });

    test('nessun pagamento se i conti sono in pari; chi non partecipa più resta nei conti', () {
      final a = PersonBalance(_p('a'))..paidCents = 500..shareCents = 500;
      expect(BudgetSummary.settle([a]), isEmpty);

      final payer = PersonBalance(_p('ex'))..paidCents = 900;
      final b = PersonBalance(_p('b'))..shareCents = 450;
      final c = PersonBalance(_p('c'))..shareCents = 450;
      expect([for (final s in BudgetSummary.settle([payer, b, c])) (s.from.userId, s.to.userId, s.cents)], [('b', 'ex', 450), ('c', 'ex', 450)]);
    });

    test('M50: stessi rimborsi del server (BalanceTests in DebtReminderTests.cs)', () {
      const a = '00000000-0000-0000-0000-00000000000a', b = '00000000-0000-0000-0000-00000000000b';
      const c = '00000000-0000-0000-0000-00000000000c', d = '00000000-0000-0000-0000-00000000000d';
      Map<String, dynamic> person(String id) => {'userId': id, 'displayName': id.substring(35)};
      var n = 0;
      Map<String, dynamic> expense(num amount, String paidBy, List<String> split, {String category = 'Food', String mode = 'Equal', List<num> weights = const []}) => {
            'id': 'e-${n++}', 'description': 'x', 'category': category, 'amount': amount, 'currency': 'EUR', 'exchangeRate': 1,
            'amountInTripCurrency': amount, 'paidBy': person(paidBy), 'splitBetween': [for (final id in split) person(id)],
            'splitMode': mode, 'splitWeights': weights,
          };
      List<(String, String, int)> settle(List<String> members, List<Map<String, dynamic>> expenses) {
        final trip = Trip.fromJson(tripJson()
          ..['members'] = [for (final id in members) {...person(id), 'email': '$id@example.com', 'role': 'Editor'}]
          ..['expenses'] = expenses);
        return [for (final s in BudgetSummary.of(trip).settlements) (s.from.userId.substring(35), s.to.userId.substring(35), s.cents)];
      }

      expect(settle([d, c, b, a], [
        expense(100, a, [c, b, a]),
        expense(50, b, [c, d], mode: 'Shares', weights: [2, 1]),
        expense(20, c, [a], category: 'Settlement'),
        expense(10, d, [a, b], mode: 'Amounts', weights: [3.335, 6.665]),
      ]), [('c', 'a', 4332), ('d', 'b', 667), ('c', 'b', 334)]);
      // A parità di importo, in ordine di id.
      expect(settle([d, c, b, a], [expense(30, a, [d, c, b, a])]), [('b', 'a', 750), ('c', 'a', 750), ('d', 'a', 750)]);

      // C e D non partecipano più: restano nei rimborsi, ma i promemoria sono solo tra A e B (Balances.BetweenMembers).
      final withFormer = [expense(90, a, [a, b, c]), expense(40, d, [b])];
      expect(settle([a, b], withFormer), [('b', 'a', 6000), ('c', 'd', 3000), ('b', 'd', 1000)]);
      final trip = Trip.fromJson(tripJson()
        ..['members'] = [for (final id in [a, b]) {...person(id), 'email': '$id@example.com', 'role': 'Editor'}]
        ..['expenses'] = withFormer);
      expect([for (final s in BudgetSummary.of(trip).remindable) (s.from.userId.substring(35), s.to.userId.substring(35), s.cents)], [('b', 'a', 6000)]);
    });

    test('importi scritti all’italiana', () {
      expect([parseCents('12,5'), parseCents('12.50'), parseCents('1.234,56'), parseCents(' 7 '), parseCents('3,456'), parseCents('abc')],
          [1250, 1250, 123456, 700, null, null]);
      expect([Fmt.money(123456, 'EUR'), Fmt.money(-990, 'GBP'), Fmt.money(12000, 'SEK')], ['1.234,56 €', '−9,90 £', '120,00 SEK']);
      expect([Fmt.fileSize(900), Fmt.fileSize(820000), Fmt.fileSize(1468006)], ['900 B', '801 KB', '1,4 MB']);
    });
  });

  group('spese offline', () {
    Map<String, dynamic> trip() => tripJson()
      ..['members'] = [
        {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
        {'userId': 'u-2', 'email': 'marco@example.com', 'displayName': 'Marco Rossi', 'role': 'Editor'},
      ];

    test('si aggiungono con l’id del dispositivo, si modificano e si eliminano', () {
      final created = applyOffline(trip(), 'POST', '/api/trips/t-1/expenses', {
        'id': 'e-local', 'description': ' Gelato ', 'category': 'Food', 'amount': 7.5, 'currency': 'EUR', 'paidByUserId': 'u-2', 'splitBetween': <String>[],
      })!;
      final expense = (created.trip['expenses'] as List).single as Map;
      expect((expense['id'], expense['description'], expense['amountInTripCurrency']), ('e-local', 'Gelato', 7.5));
      expect([for (final p in expense['splitBetween'] as List) p['userId']], ['u-admin', 'u-2']);
      expect(created.label, 'Nuova spesa “Gelato”');
      expect(Trip.fromJson(created.trip).expenses.single.paidBy.displayName, 'Marco Rossi');

      final updated = applyOffline(created.trip, 'PUT', '/api/trips/t-1/expenses/e-local', {
        'description': 'Gelato', 'category': 'Food', 'amount': 10, 'currency': 'chf', 'exchangeRate': 1.05, 'paidByUserId': 'u-2', 'splitBetween': ['u-2'],
      })!;
      final changed = (updated.trip['expenses'] as List).single as Map;
      expect((changed['currency'], changed['amountInTripCurrency'], (changed['splitBetween'] as List).length), ('CHF', 10.5, 1));

      final deleted = applyOffline(updated.trip, 'DELETE', '/api/trips/t-1/expenses/e-local', null)!;
      expect(deleted.trip['expenses'], isEmpty);
    });

    test('il rimborso a chi non partecipa più si segna anche offline, una spesa nuova con lui no', () {
      final withFormer = applyOffline(trip(), 'POST', '/api/trips/t-1/expenses', {
        'id': 'e-1', 'description': 'Cena', 'category': 'Food', 'amount': 30, 'currency': 'EUR', 'paidByUserId': 'u-2', 'splitBetween': <String>[],
      })!.trip;
      (withFormer['members'] as List).removeWhere((m) => (m as Map)['userId'] == 'u-2');
      final settlement = {'id': 'e-2', 'description': 'Rimborso', 'category': 'Settlement', 'amount': 15, 'currency': 'EUR', 'paidByUserId': 'u-admin', 'splitBetween': ['u-2']};
      final settled = applyOffline(withFormer, 'POST', '/api/trips/t-1/expenses', settlement)!;
      final to = Trip.fromJson(settled.trip).expenses.last.splitBetween.single;
      expect((to.displayName, to.isMember), ('Marco Rossi', false));
      expect(BudgetSummary.of(Trip.fromJson(settled.trip)).settlements, isEmpty);
      expect(applyOffline(withFormer, 'POST', '/api/trips/t-1/expenses', {...settlement, 'category': 'Food', 'paidByUserId': 'u-2', 'splitBetween': ['u-admin']}), isNull);
    });

    test('M50: i promemoria dei conti si cambiano anche offline', () {
      final edit = applyOffline(trip()..['debtReminderDays'] = 7, 'PUT', '/api/trips/t-1/debt-reminders', {'days': 0})!;
      expect((Trip.fromJson(edit.trip).debtReminderDays, edit.label), (0, 'Promemoria dei conti'));
    });

    test('senza cambio o senza descrizione serve la connessione (il server darebbe errore)', () {
      final body = {'id': 'x', 'description': 'Taxi', 'category': 'Transport', 'amount': 20, 'currency': 'USD', 'paidByUserId': 'u-admin'};
      expect(applyOffline(trip(), 'POST', '/api/trips/t-1/expenses', body), isNull);
      expect(applyOffline(trip(), 'POST', '/api/trips/t-1/expenses', {...body, 'currency': 'EUR', 'description': ' '}), isNull);
      expect(applyOffline(trip(), 'POST', '/api/trips/t-1/expenses', {...body, 'currency': 'EUR', 'paidByUserId': 'u-sconosciuto'}), isNull);
    });
  });

  group('schermate', () {
    Future<void> openSection(WidgetTester tester, String label) async {
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      // Con il font dei test le sezioni nell'intestazione possono dover scorrere.
      await tester.ensureVisible(findSection(label));
      await tester.pumpAndSettle();
      await tester.tap(findSection(label));
      await tester.pumpAndSettle();
    }

    testWidgets('segnare tutti i rimborsi chiude i conti e si possono annullare', (tester) async {
      final trips = FakeTripsRepository(withBudget: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openSection(tester, 'Spese');
      expect(tester.widget<Text>(find.byKey(const Key('budget-total'))).data, '877,05 €');

      // Con il budget sopra i saldi il pulsante può essere fuori schermo.
      await tester.ensureVisible(find.byKey(const Key('settle-all'), skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settle-all')));
      await tester.pumpAndSettle();
      expect(find.textContaining('ha dato 146,96'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-settle')));
      await tester.pumpAndSettle();

      expect(trips.expenses.where((e) => e.category == ExpenseCategory.settlement).length, 2);
      expect(find.text('Conti chiusi'), findsOneWidget);
      expect(find.text('Rimborsi segnati'), findsOneWidget);
      expect(BudgetSummary.of(await trips.get('t-roma')).totalCents, 87705);

      final first = trips.expenses.firstWhere((e) => e.category == ExpenseCategory.settlement);
      await tester.ensureVisible(find.byKey(Key('undo-settle-${first.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('undo-settle-${first.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-undo-settle')));
      await tester.pumpAndSettle();
      expect(find.text('Per pareggiare'), findsOneWidget);
      expect(find.byKey(Key('settle-${first.paidBy.userId}-${first.splitBetween.single.userId}')), findsOneWidget);
    });

    testWidgets('M50: a viaggio finito chi ha conti aperti sceglie ogni quanto il promemoria', (tester) async {
      final trips = FakeTripsRepository(withBudget: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips,
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 20, 10))]);
      await openSection(tester, 'Spese');
      await tester.ensureVisible(find.byKey(const Key('debt-reminders'), skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('Ogni 7 giorni'), findsOneWidget);

      await tester.tap(find.byKey(const Key('debt-reminders')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ogni 3 giorni').last);
      await tester.pumpAndSettle();
      expect(trips.debtReminderDays, 3);
      expect(find.text('Ogni 3 giorni'), findsOneWidget);
    });

    testWidgets('M50: prima della fine del viaggio niente promemoria dei conti', (tester) async {
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withBudget: true),
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 11, 10))]);
      await openSection(tester, 'Spese');
      expect(find.byKey(const Key('debt-reminders'), skipOffstage: false), findsNothing);
    });

    testWidgets('aggiungere una spesa aggiorna totale e conti', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openSection(tester, 'Spese');
      expect(find.text('Nessuna spesa registrata'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();
      expect(find.text('Scrivi a cosa si riferisce.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('expense-description')), 'Cena a Trastevere');
      await tester.enterText(find.byKey(const Key('expense-amount')), '90');
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();

      final expense = trips.expenses.single;
      expect((expense.amountCents, expense.paidBy.userId, expense.splitBetween.length), (9000, 'u-admin', 3));
      expect(find.byKey(const Key('budget-total')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('budget-total'))).data, '90,00 €');
      expect(find.text('Marco dà a Giulia'), findsOneWidget);
      expect(find.text('Anna dà a Giulia'), findsOneWidget);
    });

    testWidgets('M30: in un’altra valuta il cambio BCE si propone da solo, anche senza rete', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openSection(tester, 'Spese');

      Future<void> chooseCurrency(String currency) async {
        await tester.tap(find.byKey(const Key('expense-currency')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(currency).last);
        await tester.pumpAndSettle();
      }

      String rate() => tester.widget<TextField>(find.byKey(const Key('expense-rate'))).controller!.text;
      String day(DateTime d) => '${d.day} ${Fmt.monthShort(d.month)}';

      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description')), 'Fondue');
      await tester.enterText(find.byKey(const Key('expense-amount')), '100');
      await chooseCurrency('CHF');
      // Cambio del giorno lavorativo prima (il finto risponde con il giorno prima della data chiesta).
      final asked = trips.exchangeRateRequests.single.$3;
      expect(rate(), '1,06383');
      expect(find.text('Cambio BCE del ${day(asked.subtract(const Duration(days: 1)))}: pari a 106,38 €'), findsOneWidget);

      // Con la giornata scelta il cambio è di quel giorno.
      await tester.scrollUntilVisible(find.byKey(const Key('expense-day')), 200, scrollable: find.ancestor(of: find.byKey(const Key('expense-amount')), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Giorno 2').last);
      await tester.pumpAndSettle();
      final trip = await trips.get('t-roma');
      expect(trips.exchangeRateRequests.last.$3, trip.days[1].date);

      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();
      expect((trips.expenses.single.currency, trips.expenses.single.exchangeRate), ('CHF', 1.06383));

      // Senza rete: l'ultimo cambio noto per la coppia, segnalato; uno scritto a mano non si tocca.
      trips.exchangeRateFails = true;
      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-amount')), '10');
      await chooseCurrency('CHF');
      expect(rate(), '1,06383');
      expect(find.textContaining('Ultimo cambio BCE noto'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('expense-rate')), '1,1');
      await chooseCurrency('USD');
      expect(rate(), '1,1');
      expect(find.text('Pari a 11,00 €'), findsOneWidget);
    });

    testWidgets('M20: spesa divisa per quote e poi per importi', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openSection(tester, 'Spese');
      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description')), 'Hotel');
      await tester.enterText(find.byKey(const Key('expense-amount')), '120');

      // Quote: si parte da 1 a testa; Giulia (con il compagno) ne ha 2.
      final modes = tester.widget<SegmentedButton<SplitMode>>(find.byKey(const Key('expense-split-mode')));
      modes.onSelectionChanged!({SplitMode.shares});
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('expense-weight-u-2'))).controller!.text, '1');
      await tester.enterText(find.byKey(const Key('expense-weight-u-admin')), '2');
      await tester.pumpAndSettle();
      expect(find.text('60,00 €'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('save-expense')));
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();

      var expense = trips.expenses.single;
      expect(expense.splitMode, SplitMode.shares);
      expect(expense.splitWeights, [2.0, 1.0, 1.0]);
      await tester.scrollUntilVisible(find.text('Pagata da Giulia, divisa tra tutti, per quote'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Marco dà a Giulia'), findsOneWidget);

      // Importi: si parte da parti uguali; finché non fanno il totale non si salva.
      await tester.scrollUntilVisible(find.text('Hotel'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hotel'));
      await tester.pumpAndSettle();
      tester.widget<SegmentedButton<SplitMode>>(find.byKey(const Key('expense-split-mode'))).onSelectionChanged!({SplitMode.amounts});
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('expense-weight-u-admin'))).controller!.text, '40,00');
      await tester.enterText(find.byKey(const Key('expense-weight-u-admin')), '50');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gli importi superano il totale di 10,00 €.', skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('Gli importi superano il totale di 10,00 €.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('save-expense')));
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gli importi delle persone devono fare il totale della spesa.', skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('Gli importi delle persone devono fare il totale della spesa.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('expense-weight-u-2')), '30');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gli importi fanno il totale.', skipOffstage: false));
      await tester.pumpAndSettle();
      expect(find.text('Gli importi fanno il totale.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('save-expense')));
      await tester.tap(find.byKey(const Key('save-expense')));
      await tester.pumpAndSettle();
      expense = trips.expenses.single;
      expect(expense.splitMode, SplitMode.amounts);
      expect(expense.splitWeights, [50.0, 30.0, 40.0]);
    });

    testWidgets('chi può solo vedere non aggiunge spese né documenti', (tester) async {
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(role: TripRole.viewer, withBudget: true));
      await openSection(tester, 'Spese');
      expect(find.byKey(const Key('add-expense')), findsNothing);
      expect(find.byKey(const Key('link-expenses')), findsNothing);
      await tester.ensureVisible(find.text('Documenti (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documenti (3)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('upload-attachment')), findsNothing);
    });

    testWidgets('caricare un documento collegato a una tappa e aprirlo con un link temporaneo', (tester) async {
      final trips = FakeTripsRepository();
      final platform = FakeDocumentsPlatform((name: 'Biglietto Pantheon.pdf', bytes: List.filled(2048, 1)));
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips,
          overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
      await openSection(tester, 'Documenti');

      await tester.tap(find.byKey(const Key('upload-attachment')));
      await tester.pumpAndSettle();
      expect(find.text('2 KB'), findsOneWidget);
      await tester.tap(find.byKey(const Key('attachment-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pantheon').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-attachment')));
      await tester.pumpAndSettle();

      expect(trips.uploads.keys, ['Biglietto Pantheon.pdf']);
      expect((trips.attachments.single.dayId, trips.attachments.single.stopId), ('d-1', 's-4'));
      expect(find.text('Giorno 1, Pantheon'), findsOneWidget);

      await tester.tap(find.text('Biglietto Pantheon.pdf'));
      await tester.pumpAndSettle();
      expect(platform.opened.single.path, '/api/attachments/${trips.attachments.single.id}/content');
    });

    testWidgets('i file troppo grandi si fermano prima del caricamento', (tester) async {
      final trips = FakeTripsRepository();
      final platform = FakeDocumentsPlatform((name: 'video.pdf', bytes: List.filled(maxAttachmentBytes + 1, 0)));
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips,
          overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
      await openSection(tester, 'Documenti');
      await tester.tap(find.byKey(const Key('upload-attachment')));
      await tester.pumpAndSettle();
      expect(find.textContaining('supera 20 MB'), findsOneWidget);
      expect(trips.uploads, isEmpty);
    });
  });
}
