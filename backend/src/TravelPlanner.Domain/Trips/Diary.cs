namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Voto personale di un partecipante a una tappa (da 1 a 5 stelle) con una frase facoltativa. Uno per persona e tappa;
/// lo dà anche chi è in sola lettura. Sparisce con la tappa.
/// </summary>
public class StopReview
{
    public const int MaxCommentLength = 280;

    public Guid TripId { get; set; }

    public Guid StopId { get; set; }

    public Guid UserId { get; set; }

    /// <summary>Da 1 a 5.</summary>
    public int Rating { get; set; }

    public string? Comment { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }
}

/// <summary>
/// Voce del diario di una giornata, scritta da un partecipante (anche in sola lettura) e visibile a tutti. La modifica
/// e la elimina solo chi l'ha scritta. Sparisce con la giornata.
/// </summary>
public class DiaryEntry
{
    public const int MaxTextLength = 2000;
    /// <summary>Voci di una persona in una giornata: chi scrive tanto non toglie spazio agli altri.</summary>
    public const int MaxEntriesPerPersonPerDay = 50;

    /// <summary>Può arrivare dal client (voci scritte offline): così un nuovo invio non la duplica.</summary>
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public Guid DayId { get; set; }

    public Guid UserId { get; set; }

    public required string Text { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }
}
