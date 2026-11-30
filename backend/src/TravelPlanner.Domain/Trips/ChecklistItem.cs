namespace TravelPlanner.Domain.Trips;

/// <summary>Lista del viaggio a cui appartiene una voce.</summary>
public enum ChecklistKind
{
    /// <summary>Cose da fare prima o durante il viaggio (prenotare, comprare i biglietti…).</summary>
    Todo,

    /// <summary>Cose da mettere in valigia.</summary>
    Packing,
}

/// <summary>
/// Voce delle liste condivise del viaggio. Una voce del gruppo è fatta quando qualcuno la spunta
/// (<see cref="DoneByUserId"/>); una voce dei bagagli "per ognuno" la spunta ciascuno per sé (<see cref="CheckedBy"/>).
/// </summary>
public class ChecklistItem
{
    public const int MaxTextLength = 200;
    public const int MaxNotesLength = 500;
    public const int MaxItemsPerTrip = 500;

    /// <summary>Può arrivare dal client (voci create offline): così un nuovo invio non la duplica.</summary>
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public ChecklistKind Kind { get; set; }

    public required string Text { get; set; }

    public string? Notes { get; set; }

    /// <summary>Partecipante incaricato, facoltativo.</summary>
    public Guid? AssigneeUserId { get; set; }

    /// <summary>Scadenza, solo per le cose da fare.</summary>
    public DateOnly? DueDate { get; set; }

    /// <summary>Solo bagagli: ognuno spunta la propria (es. il documento d'identità).</summary>
    public bool PerPerson { get; set; }

    /// <summary>Posizione nella lista, da 0.</summary>
    public int SortOrder { get; set; }

    public Guid? DoneByUserId { get; set; }

    public DateTimeOffset? DoneAt { get; set; }

    /// <summary>Chi ha già spuntato una voce "per ognuno".</summary>
    public List<Guid> CheckedBy { get; set; } = [];

    public Guid CreatedByUserId { get; set; }

    public DateTimeOffset CreatedAt { get; set; }
}
