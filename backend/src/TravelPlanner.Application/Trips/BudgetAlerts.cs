using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Avvisi del budget previsto: quasi raggiunto (dal 90%) e superato (oltre il totale). Il viaggio ricorda l'ultimo
/// avviso dato: correggere una spesa avanti e indietro non lo ripete.
/// </summary>
internal static class BudgetAlerts
{
    /// <summary>Quanto la spesa conta nel totale speso, nella valuta del viaggio (i rimborsi no).</summary>
    public static decimal Spent(Expense e) => e.Category == ExpenseCategory.Settlement ? 0 : e.AmountInTripCurrency;

    /// <summary>Totale speso salvato nel database, senza la modifica in corso.</summary>
    public static async Task<decimal> SpentAsync(IAppDbContext db, Guid tripId, CancellationToken ct) =>
        (await db.Expenses.AsNoTracking().Where(e => e.TripId == tripId).ToListAsync(ct)).Sum(Spent);

    /// <summary>
    /// Avvisa gli altri partecipanti se con <paramref name="spent"/> si è passata una soglia non ancora annunciata.
    /// Con il budget appena cambiato (<paramref name="budgetChanged"/>) le soglie non più raggiunte tornano da annunciare.
    /// </summary>
    public static async Task CheckAsync(IAppDbContext db, TripMutation m, decimal spent, bool budgetChanged, CancellationToken ct)
    {
        var trip = await db.Trips.FirstAsync(t => t.Id == m.TripId, ct);
        var members = await db.TripMembers.Where(x => x.TripId == m.TripId).Select(x => x.UserId).ToListAsync(ct);
        var budget = trip.Budget?.GroupTotal(members.Count);
        var level = budget is not { } total ? BudgetAlert.None
            : spent > total ? BudgetAlert.Exceeded
            : spent >= total * TripBudget.WarningRatio ? BudgetAlert.Almost
            : BudgetAlert.None;
        if (budgetChanged && level < trip.BudgetAlert)
            trip.BudgetAlert = level;
        if (level <= trip.BudgetAlert)
            return;
        trip.BudgetAlert = level;
        foreach (var member in members)
            m.Notify(member, level == BudgetAlert.Exceeded ? NotificationKind.BudgetExceeded : NotificationKind.BudgetAlmostReached, amount: budget, currency: trip.Currency);
    }
}
