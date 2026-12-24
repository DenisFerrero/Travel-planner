using TravelPlanner.Domain.Users;

namespace TravelPlanner.Domain.Trips;

public enum ExpenseCategory
{
    Lodging,
    Transport,
    Food,
    Tickets,
    Shopping,
    Other,

    /// <summary>
    /// Rimborso tra partecipanti: chi paga dà l'importo all'unica persona indicata in <see cref="Expense.SplitBetween"/>.
    /// Conta nei saldi ma non nel totale speso.
    /// </summary>
    Settlement,
}

/// <summary>Come si divide una spesa tra le persone di <see cref="Expense.SplitBetween"/>.</summary>
public enum SplitMode
{
    /// <summary>Parti uguali.</summary>
    Equal,

    /// <summary>In proporzione alle quote di <see cref="Expense.SplitWeights"/> (es. 2 per una coppia, 1 per un single).</summary>
    Shares,

    /// <summary>Importi di <see cref="Expense.SplitWeights"/>, nella valuta della spesa, che sommano il totale.</summary>
    Amounts,
}

/// <summary>
/// Spesa del viaggio, pagata da un partecipante e divisa tra <see cref="SplitBetween"/> secondo <see cref="SplitMode"/>.
/// Può essere in un'altra valuta: <see cref="ExchangeRate"/> la converte nella valuta del viaggio.
/// </summary>
public class Expense
{
    /// <summary>Un miliardo: qualche centinaio di euro in rupie o dong sono già milioni.</summary>
    public const decimal MaxAmount = 1_000_000_000m;

    /// <summary>Limite dell'importo convertito nella valuta del viaggio, per un cambio scritto male.</summary>
    public const decimal MaxConverted = 1_000_000_000_000m;

    /// <summary>Può arrivare dal client (spese create offline): così un nuovo invio non la duplica.</summary>
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public required string Description { get; set; }

    public ExpenseCategory Category { get; set; }

    public decimal Amount { get; set; }

    /// <summary>Valuta ISO 4217 della spesa.</summary>
    public required string Currency { get; set; }

    /// <summary>
    /// Unità della valuta del viaggio per un'unità della valuta della spesa (1 se coincidono), con al più
    /// <see cref="RateDecimals"/> decimali: 1 IDR vale circa 0,00006 EUR, e con meno decimali l'errore sul cambio
    /// arriverebbe all'1%.
    /// </summary>
    public decimal ExchangeRate { get; set; } = 1m;

    /// <summary>Decimali del cambio salvati (colonna numeric(20, 12)).</summary>
    public const int RateDecimals = 12;

    public Guid PaidByUserId { get; set; }

    public User PaidBy { get; set; } = null!;

    /// <summary>Partecipanti tra cui si divide la spesa.</summary>
    public List<Guid> SplitBetween { get; set; } = [];

    public SplitMode SplitMode { get; set; }

    /// <summary>Quote o importi, nello stesso ordine di <see cref="SplitBetween"/>; vuoto con le parti uguali.</summary>
    public List<decimal> SplitWeights { get; set; } = [];

    /// <summary>Giorno della spesa, se non è legata a una giornata.</summary>
    public DateOnly? Date { get; set; }

    public Guid? DayId { get; set; }

    public Guid? StopId { get; set; }

    /// <summary>Tratta di uno spostamento da cui è nata la spesa (biglietto, parcheggio, noleggio, taxi).</summary>
    public Guid? JourneyLegId { get; set; }

    public string? Notes { get; set; }

    public Guid CreatedByUserId { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public decimal AmountInTripCurrency => Math.Round(Amount * ExchangeRate, 2, MidpointRounding.AwayFromZero);
}

/// <summary>Documento del viaggio (biglietto, prenotazione, foto) collegabile a giornata, tappa, pernottamento, tratta di uno spostamento o spesa.</summary>
public class Attachment
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public required string FileName { get; set; }

    public required string ContentType { get; set; }

    public long Size { get; set; }

    /// <summary>Percorso nello spazio di archiviazione (es. "trips/{tripId}/{id}").</summary>
    public required string StorageKey { get; set; }

    public Guid? DayId { get; set; }

    public Guid? StopId { get; set; }

    public Guid? LodgingId { get; set; }

    /// <summary>Tratta di uno spostamento a cui appartiene (es. la carta d'imbarco del volo).</summary>
    public Guid? JourneyLegId { get; set; }

    public Guid? ExpenseId { get; set; }

    public Guid UploadedByUserId { get; set; }

    public User UploadedBy { get; set; } = null!;

    public DateTimeOffset CreatedAt { get; set; }
}
