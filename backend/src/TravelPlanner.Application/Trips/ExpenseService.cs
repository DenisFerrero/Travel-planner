using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Spese del viaggio. Riepiloghi e saldi li calcola il client dalle spese (funzionano anche offline).</summary>
public partial class ExpenseService(IAppDbContext db, TripService trips, TripMutator mutator)
{
    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, ExpenseInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (input.Id is { } id && await db.Expenses.AsNoTracking().FirstOrDefaultAsync(e => e.Id == id, ct) is { } existing)
            {
                // Stessa spesa inviata di nuovo (es. coda offline ripetuta): nessuna modifica.
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già una spesa con questo identificativo.");
            }

            var expense = new Expense { Id = input.Id ?? Guid.CreateVersion7(), TripId = tripId, Description = "", Currency = "", CreatedByUserId = userId, CreatedAt = m.Now };
            var errors = await ApplyAsync(tripId, expense, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            var spentBefore = await SpentAsync(tripId, ct);
            db.Expenses.Add(expense);
            Record(m, expense);
            NotifyInvolved(m, expense, expense.Category == ExpenseCategory.Settlement ? NotificationKind.SettlementAdded : NotificationKind.ExpenseAdded);
            await NotifyBudgetAsync(m, spentBefore, spentBefore + Spent(expense), ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid expenseId, ExpenseInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var expense = await db.Expenses.FirstOrDefaultAsync(e => e.Id == expenseId && e.TripId == tripId, ct);
            if (expense is null)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "expense", expenseId, "questa spesa", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var before = Involved(expense);
            var spentBefore = await SpentAsync(tripId, ct);
            var oldSpent = Spent(expense);
            var errors = await ApplyAsync(tripId, expense, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            Record(m, expense);
            NotifyInvolved(m, expense, NotificationKind.ExpenseChanged, before);
            await NotifyBudgetAsync(m, spentBefore, spentBefore - oldSpent + Spent(expense), ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid expenseId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var expense = await db.Expenses.FirstOrDefaultAsync(e => e.Id == expenseId && e.TripId == tripId, ct);
            if (expense is null)
                return ServiceResult<bool>.NotFound();
            db.Expenses.Remove(expense);
            m.Delete("expense", expenseId);
            NotifyInvolved(m, expense, NotificationKind.ExpenseDeleted);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Quanto la spesa conta nel totale speso, nella valuta del viaggio (i rimborsi no).</summary>
    private static decimal Spent(Expense e) => e.Category == ExpenseCategory.Settlement ? 0 : e.AmountInTripCurrency;

    /// <summary>Totale speso salvato nel database, prima della modifica in corso.</summary>
    private async Task<decimal> SpentAsync(Guid tripId, CancellationToken ct) =>
        (await db.Expenses.AsNoTracking().Where(e => e.TripId == tripId).ToListAsync(ct)).Sum(Spent);

    /// <summary>
    /// Avvisa tutti i partecipanti quando la modifica fa superare il 90% o il totale del budget previsto: solo nel
    /// momento in cui si supera la soglia, non a ogni spesa successiva.
    /// </summary>
    private async Task NotifyBudgetAsync(TripMutation m, decimal before, decimal after, CancellationToken ct)
    {
        if (after <= before)
            return;
        var trip = await db.Trips.AsNoTracking().Where(t => t.Id == m.TripId).Select(t => new { t.Budget, t.Currency }).FirstAsync(ct);
        var members = await db.TripMembers.Where(x => x.TripId == m.TripId).Select(x => x.UserId).ToListAsync(ct);
        if (trip.Budget?.GroupTotal(members.Count) is not { } budget)
            return;
        NotificationKind? kind = before < budget && after >= budget ? NotificationKind.BudgetExceeded
            : before < budget * TripBudget.WarningRatio && after >= budget * TripBudget.WarningRatio && after < budget ? NotificationKind.BudgetAlmostReached
            : null;
        if (kind is null)
            return;
        foreach (var member in members)
            m.Notify(member, kind.Value, amount: budget, currency: trip.Currency);
    }

    /// <summary>Chi ha pagato e chi divide la spesa.</summary>
    private static HashSet<Guid> Involved(Expense e) => [e.PaidByUserId, .. e.SplitBetween];

    /// <summary>Avvisa chi la spesa riguarda, prima e dopo la modifica.</summary>
    private static void NotifyInvolved(TripMutation m, Expense e, NotificationKind kind, IEnumerable<Guid>? before = null)
    {
        foreach (var userId in Involved(e).Union(before ?? []))
            m.Notify(userId, kind, e.Description, e.Amount, e.Currency);
    }

    private static void Record(TripMutation m, Expense e) => m.Upsert("expense", e.Id, new
    {
        e.Description,
        e.Category,
        e.Amount,
        e.Currency,
        e.ExchangeRate,
        e.PaidByUserId,
        e.SplitBetween,
        e.Date,
        e.DayId,
        e.StopId,
        e.JourneyLegId,
        e.Notes,
    });

    private async Task<ValidationErrors> ApplyAsync(Guid tripId, Expense expense, ExpenseInput input, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        var trip = await db.Trips.AsNoTracking().FirstAsync(t => t.Id == tripId, ct);
        var members = await db.TripMembers.Where(x => x.TripId == tripId).Select(x => x.UserId).ToListAsync(ct);

        var description = input.Description?.Trim();
        errors.Require(!string.IsNullOrEmpty(description) && description.Length <= 200, "description", "Indica a cosa si riferisce la spesa (massimo 200 caratteri).");
        errors.Require(input.Category is not null, "category", "Scegli una categoria.");
        errors.Require(input.Amount is > 0 and <= Expense.MaxAmount && decimal.Round(input.Amount.Value, 2) == input.Amount, "amount",
            "L'importo deve essere maggiore di zero, con al massimo due decimali.");

        var currency = string.IsNullOrWhiteSpace(input.Currency) ? trip.Currency : input.Currency.Trim().ToUpperInvariant();
        errors.Require(CurrencyCode().IsMatch(currency), "currency", "Valuta non valida: usa il codice di tre lettere, es. EUR.");
        // Con i decimali che si salvano: la spesa mostrata subito è quella che si rilegge dopo.
        var rate = currency == trip.Currency ? 1m
            : input.ExchangeRate is { } r ? Math.Round(r, Expense.RateDecimals, MidpointRounding.AwayFromZero) : (decimal?)null;
        errors.Require(rate is > 0 and <= 1_000_000m, "exchangeRate", $"Indica il cambio: quanti {trip.Currency} vale 1 {currency}.");

        // Chi non partecipa più resta valido solo se era già indicato nella spesa; in un rimborso anche se compare nelle
        // spese del viaggio, così i conti con lui si possono chiudere.
        var former = new HashSet<Guid>();
        if (input.Category == ExpenseCategory.Settlement)
            foreach (var e in await db.Expenses.AsNoTracking().Where(e => e.TripId == tripId).Select(e => new { e.PaidByUserId, e.SplitBetween }).ToListAsync(ct))
                former.UnionWith(e.SplitBetween.Append(e.PaidByUserId));
        bool Allowed(Guid id) => members.Contains(id) || expense.PaidByUserId == id || expense.SplitBetween.Contains(id) || former.Contains(id);
        var paidBy = input.PaidByUserId ?? Guid.Empty;
        errors.Require(paidBy != Guid.Empty && Allowed(paidBy), "paidByUserId", "Indica chi ha pagato tra i partecipanti.");
        var split = input.SplitBetween is { Count: > 0 } chosen ? chosen.Distinct().ToList() : members;
        errors.Require(split.All(Allowed), "splitBetween", "La spesa si può dividere solo tra i partecipanti del viaggio.");
        if (input.Category == ExpenseCategory.Settlement)
            errors.Require(split.Count == 1 && split[0] != paidBy, "splitBetween", "Un rimborso va da una persona a un'altra.");

        var mode = input.SplitMode ?? SplitMode.Equal;
        var weights = input.SplitWeights ?? [];
        if (mode != SplitMode.Equal)
        {
            errors.Require(input.Category != ExpenseCategory.Settlement, "splitMode", "Un rimborso non si divide.");
            errors.Require(input.SplitBetween is { Count: > 0 } chosenPeople && chosenPeople.Distinct().Count() == chosenPeople.Count && weights.Count == chosenPeople.Count,
                "splitWeights", "Indica una quota o un importo per ogni persona tra cui si divide la spesa.");
            errors.Require(weights.All(w => decimal.Round(w, 2) == w), "splitWeights", "Quote e importi possono avere al massimo due decimali.");
            if (mode == SplitMode.Shares)
                errors.Require(weights.All(w => w is > 0 and <= 1000), "splitWeights", "Le quote devono essere maggiori di zero (es. 1, 2 o 0,5).");
            else
                errors.Require(weights.All(w => w >= 0) && weights.Sum() == input.Amount, "splitWeights", "Gli importi delle persone devono sommare il totale della spesa.");
        }

        var dayId = input.DayId;
        if (input.StopId is { } stopId)
        {
            // La giornata è quella in cui la tappa è adesso: il modulo (o la coda offline) può avere ancora quella di
            // prima di uno spostamento o di uno scambio di giornate.
            var stopDay = await db.Stops.Where(s => s.Id == stopId && db.TripDays.Any(d => d.Id == s.DayId && d.TripId == tripId))
                .Select(s => (Guid?)s.DayId).FirstOrDefaultAsync(ct);
            errors.Require(stopDay is not null, "stopId", "La tappa non appartiene al viaggio.");
            dayId = stopDay ?? dayId;
        }
        else if (dayId is { } day)
            errors.Require(await db.TripDays.AnyAsync(d => d.Id == day && d.TripId == tripId, ct), "dayId", "La giornata non appartiene al viaggio.");
        errors.Require(input.Date is null || input.Date >= trip.StartDate.AddDays(-60) && input.Date <= trip.EndDate.AddDays(60), "date",
            "La data è troppo lontana da quelle del viaggio.");
        errors.Require(input.Notes is not { Length: > 2000 }, "notes", "Le note possono avere al massimo 2000 caratteri.");
        if (input.JourneyLegId is { } legId)
            errors.Require(await db.JourneyLegs.AnyAsync(l => l.Id == legId && db.Journeys.Any(j => j.Id == l.JourneyId && j.TripId == tripId), ct), "journeyLegId",
                "La tratta non appartiene al viaggio.");
        if (errors.Any)
            return errors;

        expense.Description = description!;
        expense.Category = input.Category!.Value;
        expense.Amount = input.Amount!.Value;
        expense.Currency = currency;
        expense.ExchangeRate = rate!.Value;
        expense.PaidByUserId = paidBy;
        expense.SplitBetween = split;
        expense.SplitMode = mode;
        expense.SplitWeights = mode == SplitMode.Equal ? [] : weights;
        expense.Date = input.Date;
        expense.DayId = dayId;
        expense.StopId = input.StopId;
        expense.JourneyLegId = input.JourneyLegId;
        expense.Notes = Text.Clean(input.Notes);
        return errors;
    }

    [GeneratedRegex("^[A-Z]{3}$")]
    private static partial Regex CurrencyCode();
}
