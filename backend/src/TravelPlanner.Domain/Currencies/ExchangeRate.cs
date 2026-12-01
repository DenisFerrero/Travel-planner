namespace TravelPlanner.Domain.Currencies;

/// <summary>
/// Cambio di riferimento della Banca Centrale Europea di un giorno lavorativo: quante unità di
/// <see cref="Currency"/> vale 1 euro. I cambi tra due valute qualsiasi si calcolano passando dall'euro.
/// </summary>
public class ExchangeRate
{
    public DateOnly Date { get; set; }

    /// <summary>Codice ISO 4217 (es. "CHF"); mai "EUR", che vale sempre 1.</summary>
    public required string Currency { get; set; }

    public decimal PerEuro { get; set; }
}
