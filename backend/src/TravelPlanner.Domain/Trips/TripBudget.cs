namespace TravelPlanner.Domain.Trips;

/// <summary>Budget previsto per una categoria di spese (mai i rimborsi).</summary>
public record CategoryBudget(ExpenseCategory Category, decimal Amount);

/// <summary>
/// Budget previsto del viaggio, nella valuta del viaggio: un totale e/o un importo per categoria. Con
/// <see cref="PerPerson"/> gli importi sono a persona e per il gruppo si moltiplicano per i partecipanti attuali.
/// </summary>
public record TripBudget(decimal? Total, bool PerPerson, List<CategoryBudget> Categories)
{
    /// <summary>Soglia oltre la quale il budget è "quasi finito".</summary>
    public const decimal WarningRatio = 0.9m;

    /// <summary>Limite di un totale o di una categoria.</summary>
    public const decimal MaxAmount = Expense.MaxAmount;

    /// <summary>Totale previsto per il gruppo: il totale indicato o, se manca, la somma delle categorie.</summary>
    public decimal? GroupTotal(int members)
    {
        var total = Total ?? (Categories.Count > 0 ? Categories.Sum(c => c.Amount) : null);
        return total is { } t && PerPerson ? t * Math.Max(members, 1) : total;
    }
}

/// <summary>Avviso dato al gruppo sul budget previsto.</summary>
public enum BudgetAlert
{
    None,

    /// <summary>Spese dal 90% del budget.</summary>
    Almost,

    /// <summary>Spese oltre il budget.</summary>
    Exceeded,
}
