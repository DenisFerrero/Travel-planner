import '../../../core/dates.dart';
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

/// Riepilogo delle spese nella valuta del viaggio. Si calcola sul dispositivo, così funziona anche offline. Il server
/// rifà lo stesso calcolo per i promemoria dei conti (`Balances.cs`): se cambia uno va cambiato l'altro.
class BudgetSummary {
  const BudgetSummary({
    required this.totalCents,
    required this.byCategory,
    required this.people,
    required this.settlements,
    required this.reimbursements,
    this.remindable = const [],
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

  /// Rimborsi tra partecipanti attuali: quelli dei promemoria dei conti (`Balances.BetweenMembers` sul server). Con
  /// chi è uscito dal viaggio i conti restano e si possono saldare, ma senza promemoria.
  final List<Settlement> remindable;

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

    final settlements = settle(people.values.toList());
    final members = {for (final m in trip.members) m.userId};
    return BudgetSummary(
      totalCents: total,
      byCategory: [for (final c in categories.entries) (c.key, c.value)]..sort((a, b) => b.$2.compareTo(a.$2)),
      people: people.values.toList(),
      settlements: settlements,
      reimbursements: [for (final e in trip.expenses.reversed) if (e.category.isSettlement) e],
      remindable: [for (final s in settlements) if (members.contains(s.from.userId) && members.contains(s.to.userId)) s],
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
    // Prodotti con BigInt: importi grandi (VND, IDR) per pesi in centesimi superano 2^53, oltre cui nel browser gli
    // interi perdono cifre (e anche i 64 bit, come sul server con Int128).
    final total = BigInt.from(units.fold(0, (a, b) => a + b));
    final big = BigInt.from(cents);
    BigInt product(int i) => big * BigInt.from(units[i]);
    final order = [for (var i = 0; i < people.length; i++) i]..sort((a, b) => people[a].userId.compareTo(people[b].userId));
    final parts = {for (final i in order) i: (product(i) ~/ total).toInt()};
    var left = cents - parts.values.fold(0, (a, b) => a + b);
    final byRemainder = [...order]..sort((a, b) {
      final byLeft = (product(b) % total).compareTo(product(a) % total);
      return byLeft != 0 ? byLeft : order.indexOf(a).compareTo(order.indexOf(b));
    });
    for (final i in byRemainder) {
      if (left == 0) break;
      parts[i] = parts[i]! + 1;
      left--;
    }
    return [for (final i in order) (people[i], parts[i]!)];
  }

  /// Pochi pagamenti per pareggiare: chi deve di più paga chi deve ricevere di più, finché i conti tornano. A parità di
  /// importo, in ordine di id (come sul server).
  static List<Settlement> settle(List<PersonBalance> balances) {
    final creditors = [for (final b in balances) if (b.balanceCents > 0) (b.person, b.balanceCents)];
    final debtors = [for (final b in balances) if (b.balanceCents < 0) (b.person, -b.balanceCents)];
    final result = <Settlement>[];
    while (creditors.isNotEmpty && debtors.isNotEmpty) {
      creditors.sort(_larger);
      debtors.sort(_larger);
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

  static int _larger((PersonRef, int) a, (PersonRef, int) b) =>
      a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.userId.compareTo(b.$1.userId);
}

/// Come vanno le spese rispetto al budget.
enum BudgetStatus {
  ok,

  /// Oltre il 90%.
  warning,
  over;

  static BudgetStatus of(int spentCents, int plannedCents) => spentCents > plannedCents
      ? over
      : spentCents * 10 >= plannedCents * 9
          ? warning
          : ok;
}

/// Budget di una categoria confrontato con lo speso.
class CategoryPlan {
  const CategoryPlan({required this.category, required this.plannedCents, required this.spentCents});

  final ExpenseCategory category;
  final int plannedCents;
  final int spentCents;

  BudgetStatus get status => BudgetStatus.of(spentCents, plannedCents);
}

/// Budget previsto confrontato con lo speso, per il gruppo e nella valuta del viaggio. Si calcola sul dispositivo.
class BudgetPlan {
  const BudgetPlan({
    required this.plannedCents,
    required this.spentCents,
    required this.people,
    required this.categories,
    this.forecastCents,
  });

  /// Totale previsto per il gruppo.
  final int plannedCents;
  final int spentCents;
  final int people;

  /// Categorie con un budget, nell'ordine delle categorie.
  final List<CategoryPlan> categories;

  /// Stima a fine viaggio se si continua a spendere così (solo a viaggio in corso).
  final int? forecastCents;

  /// Quanto resta; negativo se si è sforato.
  int get remainingCents => plannedCents - spentCents;

  BudgetStatus get status => BudgetStatus.of(spentCents, plannedCents);

  /// Parte spesa, da 0 in su (oltre 1 se si è sforato).
  double get ratio => plannedCents <= 0 ? 0 : spentCents / plannedCents;

  /// Null se il viaggio non ha un budget. [today] serve per la stima a viaggio in corso.
  static BudgetPlan? of(Trip trip, BudgetSummary summary, DateTime today) {
    final budget = trip.budget;
    if (budget == null || budget.isEmpty) return null;
    final people = trip.members.isEmpty ? 1 : trip.members.length;
    final spentBy = {for (final (category, cents) in summary.byCategory) category: cents};

    // Speso finora / giorni trascorsi × giorni totali, dal secondo giorno a quello prima della fine.
    int? forecast;
    final day = DateTime(today.year, today.month, today.day);
    final elapsed = daysBetween(trip.startDate, day) + 1;
    final total = daysBetween(trip.startDate, trip.endDate) + 1;
    if (elapsed >= 1 && elapsed < total && summary.totalCents > 0) forecast = (summary.totalCents * total / elapsed).round();

    return BudgetPlan(
      plannedCents: budget.groupTotalCents(people),
      spentCents: summary.totalCents,
      people: people,
      categories: [
        for (final c in ExpenseCategory.spending)
          if (budget.categoryCents(c) case final cents?)
            CategoryPlan(category: c, plannedCents: budget.groupCents(cents, people), spentCents: spentBy[c] ?? 0),
      ],
      forecastCents: forecast,
    );
  }
}
