namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Pagina ricordo del viaggio: un link in sola lettura, con scadenza, per chi non ha l'app. Uno per viaggio.
/// Il link non è salvato: il server lo ricava da <see cref="TokenSeed"/> con il proprio segreto (così si può mostrare
/// di nuovo a chi lo gestisce) e nel database resta solo <see cref="TokenHash"/>, che serve a ritrovarlo.
/// Rigenerare il link vuol dire cambiare <see cref="TokenSeed"/>: quello vecchio smette di funzionare.
/// </summary>
public class TripMemory
{
    public static readonly int[] LifetimeDays = [7, 30, 365];

    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid TripId { get; set; }

    /// <summary>Valore casuale da cui il server ricava il token del link (con il suo segreto).</summary>
    public Guid TokenSeed { get; set; } = Guid.NewGuid();

    /// <summary>Hash del token del link (HMAC con il segreto del server).</summary>
    public required string TokenHash { get; set; }

    /// <summary>Lingua della pagina: "it", "en" o "es".</summary>
    public required string Language { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    public bool IncludeMap { get; set; } = true;

    public bool IncludePhotos { get; set; } = true;

    /// <summary>Totale speso e per categoria; i conti tra le persone non compaiono mai.</summary>
    public bool IncludeExpenses { get; set; }

    /// <summary>Solo il nome di battesimo dei partecipanti.</summary>
    public bool IncludeParticipants { get; set; } = true;

    /// <summary>Note di giornate e tappe, che a volte contengono codici di prenotazione o dettagli privati.</summary>
    public bool IncludeNotes { get; set; }

    /// <summary>"Ci siamo stati", voti con le frasi (nome di battesimo) e diario delle giornate.</summary>
    public bool IncludeDiary { get; set; }

    public Guid CreatedByUserId { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }
}
