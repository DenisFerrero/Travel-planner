import '../data/trip_models.dart';

/// Conti di una persona: spese anticipate, sua parte delle spese e rimborsi dati o ricevuti.
/// Il saldo positivo vuol dire che deve ricevere.
class PersonBalance {
  PersonBalance(this.person);

  final PersonRef person;

  /// Spese vere che ha pagato (i rimborsi no).
  int paidCents = 0;

  /// Sua parte delle spese vere: la somma delle quote è il totale speso.
  int shareCents = 0;

  /// Rimborsi che ha dato ad altri.
  int givenCents = 0;

  /// Rimborsi che ha ricevuto.
  int receivedCents = 0;

  int get balanceCents => paidCents - shareCents + givenCents - receivedCents;
}

/// Pagamento che pareggia i conti: [from] dà [cents] a [to].
class Settlement {
  const Settlement({required this.from, required this.to, required this.cents});

  final PersonRef from;
  final PersonRef to;
  final int cents;
}

/// Riepilogo delle spese nella valuta del viaggio. Si calcola sul dispositivo, così funziona anche offline.
class BudgetSummary {
  const BudgetSummary({
    required this.totalCents,
    required this.byCategory,
    required this.people,
    required this.settlements,
    required this.reimbursements,
  });

  /// Totale speso: i rimborsi tra partecipanti non contano.
  final int totalCents;

  /// Categorie con spese, dalla più costosa.
  final List<(ExpenseCategory, int)> byCategory;

  /// Partecipanti attuali (anche senza spese) e poi chi non partecipa più ma compare nelle spese.
  final List<PersonBalance> people;
  final List<Settlement> settlements;

  /// Rimborsi già segnati come pagati, dal più recente.
  final List<Expense> reimbursements;

  /// Conti chiusi: dopo almeno un rimborso nessuno deve più niente.
  bool get closed => settlements.isEmpty && reimbursements.isNotEmpty;

  factory BudgetSummary.of(Trip trip) {
    final people = <String, PersonBalance>{
      for (final m in trip.members) m.userId: PersonBalance(PersonRef(userId: m.userId, displayName: m.displayName)),
    };
    PersonBalance of(PersonRef p) => people.putIfAbsent(p.userId, () => PersonBalance(p));

    var total = 0;
    final categories = <ExpenseCategory, int>{};
    for (final e in trip.expenses) {
      // Un rimborso sposta soldi tra due persone: non è una spesa anticipata né una quota.
      if (e.category.isSettlement) {
        of(e.paidBy).givenCents += e.tripAmountCents;
        for (final (person, cents) in splitEvenly(e.tripAmountCents, e.splitBetween)) {
          of(person).receivedCents += cents;
        }
        continue;
      }
      total += e.tripAmountCents;
      categories.update(e.category, (v) => v + e.tripAmountCents, ifAbsent: () => e.tripAmountCents);
      of(e.paidBy).paidCents += e.tripAmountCents;
      for (final (person, cents) in splitWeighted(e.tripAmountCents, e.splitBetween, e.splitMode == SplitMode.equal ? null : e.splitWeights)) {
        of(person).shareCents += cents;
      }
    }

    return BudgetSummary(
      totalCents: total,
      byCategory: [for (final c in categories.entries) (c.key, c.value)]..sort((a, b) => b.$2.compareTo(a.$2)),
      people: people.values.toList(),
      settlements: settle(people.values.toList()),
      reimbursements: [for (final e in trip.expenses.reversed) if (e.category.isSettlement) e],
    );
  }

  /// Parti uguali al centesimo: i centesimi avanzati vanno ai primi in ordine di id, sempre gli stessi.
  static List<(PersonRef, int)> splitEvenly(int cents, List<PersonRef> people) => splitWeighted(cents, people, null);

  /// Divisione in proporzione a [weights] (quote, o importi nella valuta della spesa), che torna al centesimo:
  /// ognuno ha la sua parte arrotondata per difetto e i centesimi avanzati vanno a chi ha il resto più grande
  /// (a parità, in ordine di id). Senza pesi validi, parti uguali. Gli importi nella stessa valuta del viaggio
  /// tornano esattamente; in un'altra valuta si convertono in proporzione.
  static List<(PersonRef, int)> splitWeighted(int cents, List<PersonRef> people, List<double>? weights) {
    if (people.isEmpty) return const [];
    // Al centesimo di quota: interi, così il calcolo è esatto.
    var units = [for (var i = 0; i < people.length; i++) weights == null || weights.length != people.length ? 1 : (weights[i] * 100).round()];
    if (units.any((u) => u < 0) || units.fold(0, (a, b) => a + b) == 0) units = [for (final _ in people) 1];
    final total = units.fold(0, (a, b) => a + b);
    final order = [for (var i = 0; i < people.length; i++) i]..sort((a, b) => people[a].userId.compareTo(people[b].userId));
    final parts = {for (final i in order) i: cents * units[i] ~/ total};
    var left = cents - parts.values.fold(0, (a, b) => a + b);
    final byRemainder = [...order]..sort((a, b) => (cents * units[b] % total).compareTo(cents * units[a] % total));
    for (final i in byRemainder) {
      if (left == 0) break;
      parts[i] = parts[i]! + 1;
      left--;
    }
    return [for (final i in order) (people[i], parts[i]!)];
  }

  /// Pochi pagamenti per pareggiare: chi deve di più paga chi deve ricevere di più, finché i conti tornano.
  static List<Settlement> settle(List<PersonBalance> balances) {
    final creditors = [for (final b in balances) if (b.balanceCents > 0) (b.person, b.balanceCents)];
    final debtors = [for (final b in balances) if (b.balanceCents < 0) (b.person, -b.balanceCents)];
    final result = <Settlement>[];
    while (creditors.isNotEmpty && debtors.isNotEmpty) {
      creditors.sort((a, b) => b.$2.compareTo(a.$2));
      debtors.sort((a, b) => b.$2.compareTo(a.$2));
      final (to, credit) = creditors.first;
      final (from, debt) = debtors.first;
      final cents = credit < debt ? credit : debt;
      result.add(Settlement(from: from, to: to, cents: cents));
      if (credit == cents) {
        creditors.removeAt(0);
      } else {
        creditors[0] = (to, credit - cents);
      }
      if (debt == cents) {
        debtors.removeAt(0);
      } else {
        debtors[0] = (from, debt - cents);
      }
    }
    return result;
  }
}
