using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Persona citata da spese o allegati; <see cref="IsMember"/> = false se non partecipa più al viaggio.</summary>
/// <param name="Deleted">Account eliminato: il nome è un segnaposto e l'app scrive il suo testo tradotto.</param>
public record PersonDto(Guid UserId, string DisplayName, bool IsMember, bool Deleted = false);

/// <summary>Spesa con l'importo già convertito nella valuta del viaggio.</summary>
public record ExpenseDto(
    Guid Id,
    string Description,
    ExpenseCategory Category,
    decimal Amount,
    string Currency,
    decimal ExchangeRate,
    decimal AmountInTripCurrency,
    PersonDto PaidBy,
    List<PersonDto> SplitBetween,
    DateOnly? Date,
    Guid? DayId,
    Guid? StopId,
    string? Notes,
    DateTimeOffset CreatedAt,
    SplitMode SplitMode,
    List<decimal> SplitWeights,
    Guid? JourneyLegId = null);

public record AttachmentDto(
    Guid Id,
    string FileName,
    string ContentType,
    long Size,
    Guid? DayId,
    Guid? StopId,
    Guid? LodgingId,
    Guid? ExpenseId,
    PersonDto UploadedBy,
    DateTimeOffset CreatedAt,
    Guid? JourneyLegId = null);

/// <summary>
/// Nuova spesa o modifica. <see cref="Id"/>: facoltativo, lo genera il client per le spese create offline
/// (un secondo invio con lo stesso id non la duplica). <see cref="ExchangeRate"/>: obbligatorio se la valuta
/// è diversa da quella del viaggio. <see cref="SplitBetween"/> vuoto o assente = tutti i partecipanti, in parti uguali.
/// Con <see cref="SplitMode"/> Shares o Amounts, <see cref="SplitWeights"/> dà quote o importi nello stesso ordine.
/// <see cref="JourneyLegId"/>: tratta da cui nasce la spesa ("Aggiungi come spesa" su biglietto, parcheggio, noleggio, taxi).
/// </summary>
public record ExpenseInput(
    Guid? Id,
    string? Description,
    ExpenseCategory? Category,
    decimal? Amount,
    string? Currency,
    decimal? ExchangeRate,
    Guid? PaidByUserId,
    List<Guid>? SplitBetween,
    DateOnly? Date,
    Guid? DayId,
    Guid? StopId,
    string? Notes,
    long? BaseVersion = null,
    SplitMode? SplitMode = null,
    List<decimal>? SplitWeights = null,
    Guid? JourneyLegId = null);

/// <summary>Collegamenti di un allegato (tutti facoltativi).</summary>
public record AttachmentLinks(Guid? DayId, Guid? StopId, Guid? LodgingId, Guid? ExpenseId, Guid? JourneyLegId = null);

/// <summary>Indirizzo temporaneo per aprire o scaricare un allegato senza intestazioni di autenticazione.</summary>
public record AttachmentLinkDto(string Url, DateTimeOffset ExpiresAt);
