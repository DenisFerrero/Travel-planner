using System.Globalization;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Pagamento che pareggia i conti: <see cref="From"/> dà <see cref="Cents"/> a <see cref="To"/>.</summary>
public record Settlement(Guid From, Guid To, long Cents);

/// <summary>
/// Saldi e rimborsi suggeriti nella valuta del viaggio, al centesimo. Stesso calcolo di <c>BudgetSummary</c> nell'app
/// (<c>app/lib/features/trips/application/budget.dart</c>): se cambia uno va cambiato l'altro, perché i promemoria
/// devono dire quello che si vede nella scheda Spese. I casi di prova sono gli stessi nei test delle due parti.
/// </summary>
public static class Balances
{
    /// <summary>Saldo di ognuno (positivo: deve ricevere), anche dei partecipanti senza spese.</summary>
    public static Dictionary<Guid, long> Of(IEnumerable<Expense> expenses, IEnumerable<Guid> members)
    {
        var balances = members.Distinct().ToDictionary(id => id, _ => 0L);
        void Add(Guid id, long cents) => balances[id] = balances.GetValueOrDefault(id) + cents;

        foreach (var e in expenses)
        {
            var cents = Cents(e.AmountInTripCurrency);
            // Un rimborso sposta soldi tra due persone: chi lo dà ha un credito in più, chi lo riceve uno in meno.
            if (e.Category == ExpenseCategory.Settlement)
            {
                Add(e.PaidByUserId, cents);
                foreach (var (person, part) in Split(cents, e.SplitBetween, null))
                    Add(person, -part);
                continue;
            }
            Add(e.PaidByUserId, cents);
            foreach (var (person, part) in Split(cents, e.SplitBetween, e.SplitMode == SplitMode.Equal ? null : e.SplitWeights))
                Add(person, -part);
        }
        return balances;
    }

    /// <summary>
    /// Rimborsi tra partecipanti attuali: quelli di cui si mandano i promemoria (come <c>BudgetSummary.remindable</c>).
    /// Chi non partecipa più resta nei conti e si può saldare, ma non si ricorda né a lui né a chi gli deve qualcosa.
    /// </summary>
    public static List<Settlement> BetweenMembers(IEnumerable<Settlement> settlements, IEnumerable<Guid> members)
    {
        var current = members.ToHashSet();
        return [.. settlements.Where(s => current.Contains(s.From) && current.Contains(s.To))];
    }

    /// <summary>Rimborsi suggeriti per i conti di un viaggio.</summary>
    public static List<Settlement> Settle(IEnumerable<Expense> expenses, IEnumerable<Guid> members) => Settle(Of(expenses, members));

    /// <summary>
    /// Pochi pagamenti per pareggiare: chi deve di più paga chi deve ricevere di più, finché i conti tornano. A parità
    /// di importo, in ordine di id.
    /// </summary>
    public static List<Settlement> Settle(IReadOnlyDictionary<Guid, long> balances)
    {
        var creditors = balances.Where(b => b.Value > 0).Select(b => (Id: b.Key, Cents: b.Value)).ToList();
        var debtors = balances.Where(b => b.Value < 0).Select(b => (Id: b.Key, Cents: -b.Value)).ToList();
        var result = new List<Settlement>();
        while (creditors.Count > 0 && debtors.Count > 0)
        {
            creditors.Sort(Larger);
            debtors.Sort(Larger);
            var (to, credit) = creditors[0];
            var (from, debt) = debtors[0];
            var cents = Math.Min(credit, debt);
            result.Add(new Settlement(from, to, cents));
            if (credit == cents)
                creditors.RemoveAt(0);
            else
                creditors[0] = (to, credit - cents);
            if (debt == cents)
                debtors.RemoveAt(0);
            else
                debtors[0] = (from, debt - cents);
        }
        return result;
    }

    /// <summary>
    /// Divisione in proporzione ai pesi (quote, o importi nella valuta della spesa) che torna al centesimo: ognuno ha
    /// la sua parte arrotondata per difetto e i centesimi avanzati vanno a chi ha il resto più grande (a parità, in
    /// ordine di id). Senza pesi validi, parti uguali. Come <c>BudgetSummary.splitWeighted</c>, anche
    /// nell'arrotondamento dei pesi (che l'app riceve come double).
    /// </summary>
    public static List<(Guid Person, long Cents)> Split(long cents, IReadOnlyList<Guid> people, IReadOnlyList<decimal>? weights)
    {
        if (people.Count == 0)
            return [];
        var units = people.Select((_, i) => weights is null || weights.Count != people.Count
            ? 1L
            : (long)Math.Round(Number(weights[i]) * 100, MidpointRounding.AwayFromZero)).ToArray();
        if (units.Any(u => u < 0) || units.Sum() == 0)
            units = [.. people.Select(_ => 1L)];
        var total = units.Sum();
        var order = Enumerable.Range(0, people.Count).OrderBy(i => Id(people[i]), StringComparer.Ordinal).ToList();
        // Prodotto a 128 bit: importi grandi (VND, IDR) per pesi in centesimi superano i 64 bit.
        Int128 Product(int i) => (Int128)cents * units[i];
        var parts = order.ToDictionary(i => i, i => (long)(Product(i) / total));
        var left = cents - parts.Values.Sum();
        foreach (var i in order.OrderByDescending(i => Product(i) % total))
        {
            if (left == 0)
                break;
            parts[i]++;
            left--;
        }
        return [.. order.Select(i => (people[i], parts[i]))];
    }

    /// <summary>
    /// Il peso come lo legge l'app dal JSON (il double più vicino al testo): la conversione diretta da decimal a double
    /// non lo garantisce, e un'unità in meno nell'ultima cifra cambierebbe l'arrotondamento di 333,5.
    /// </summary>
    private static double Number(decimal value) => double.Parse(value.ToString(CultureInfo.InvariantCulture), CultureInfo.InvariantCulture);

    private static long Cents(decimal amount) => (long)Math.Round(amount * 100, MidpointRounding.AwayFromZero);

    /// <summary>L'id come lo scrive il JSON (e lo confronta l'app).</summary>
    private static string Id(Guid id) => id.ToString("D", CultureInfo.InvariantCulture);

    private static int Larger((Guid Id, long Cents) a, (Guid Id, long Cents) b) =>
        a.Cents != b.Cents ? b.Cents.CompareTo(a.Cents) : string.CompareOrdinal(Id(a.Id), Id(b.Id));
}
