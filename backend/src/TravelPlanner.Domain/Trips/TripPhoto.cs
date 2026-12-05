namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Foto caricata da Travel Planner nell'album Immich del viaggio. In Immich il proprietario è sempre l'utente di
/// servizio: qui resta chi l'ha caricata e i metadati che Travel Planner le ha dato (descrizione e tag), per
/// aggiornarli quando cambiano i nomi del viaggio o delle tappe.
/// </summary>
public class TripPhoto
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    /// <summary>Id della foto in Immich.</summary>
    public required string AssetId { get; set; }

    /// <summary>Chi l'ha caricata; null per le foto dell'album caricate prima che Travel Planner lo ricordasse.</summary>
    public Guid? UploadedByUserId { get; set; }

    /// <summary>Giornata e tappa decise al caricamento (data, posizione o orario dello scatto).</summary>
    public Guid? DayId { get; set; }

    public Guid? StopId { get; set; }

    /// <summary>La foto non aveva il GPS: la posizione è quella della tappa.</summary>
    public bool LocationDerived { get; set; }

    /// <summary>Descrizione e tag dati in Immich l'ultima volta (null = da applicare).</summary>
    public string? AppliedDescription { get; set; }

    /// <summary>Tag dati in Immich l'ultima volta, uno per riga.</summary>
    public string? AppliedTags { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    /// <summary>
    /// Ultima modifica che Travel Planner ha fatto in Immich (caricamento compreso): finché Immich la elabora la foto
    /// non si tocca, perché due letture dei metadati insieme li perdono.
    /// </summary>
    public DateTimeOffset? WrittenAt { get; set; }
}
