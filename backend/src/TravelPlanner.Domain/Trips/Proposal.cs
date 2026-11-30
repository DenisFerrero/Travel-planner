using TravelPlanner.Domain.Places;

namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Proposta al gruppo ("Dove ceniamo sabato?") con due o più opzioni da votare. Chi l'ha creata, o chi può modificare
/// il viaggio, la chiude scegliendo l'opzione (<see cref="WinnerOptionId"/>); un'opzione con un luogo può poi
/// diventare una tappa (<see cref="StopId"/>).
/// </summary>
public class Proposal
{
    public const int MaxQuestionLength = 200;
    public const int MaxOptions = 20;
    public const int MaxPerTrip = 200;

    /// <summary>Può arrivare dal client (proposte create offline): così un nuovo invio non la duplica.</summary>
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public required string Question { get; set; }

    /// <summary>Giornata a cui si riferisce, facoltativa: è anche quella in cui finisce la tappa scelta.</summary>
    public Guid? DayId { get; set; }

    /// <summary>Ultimo giorno per votare (data del viaggio): dopo, la proposta risulta scaduta ma si chiude a mano.</summary>
    public DateOnly? Deadline { get; set; }

    /// <summary>Ognuno può votare più opzioni.</summary>
    public bool MultipleChoice { get; set; }

    public List<ProposalOption> Options { get; set; } = [];

    public Guid CreatedByUserId { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? ClosedAt { get; set; }

    public Guid? ClosedByUserId { get; set; }

    public Guid? WinnerOptionId { get; set; }

    /// <summary>Tappa creata dall'opzione scelta.</summary>
    public Guid? StopId { get; set; }

    public bool IsOpen => ClosedAt is null;
}

/// <summary>
/// Opzione di una proposta: testo libero oppure un luogo, i cui dati sono copiati (il luogo salvato di chi propone non
/// è visibile agli altri).
/// </summary>
public class ProposalOption
{
    public const int MaxTextLength = 200;
    public const int MaxNoteLength = 500;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid ProposalId { get; set; }

    public required string Text { get; set; }

    public double? Latitude { get; set; }

    public double? Longitude { get; set; }

    public string? Address { get; set; }

    public PlaceCategory? Category { get; set; }

    public string? Note { get; set; }

    /// <summary>Posizione nella proposta, da 0.</summary>
    public int SortOrder { get; set; }

    /// <summary>Chi ha votato questa opzione.</summary>
    public List<Guid> Votes { get; set; } = [];

    public Guid CreatedByUserId { get; set; }

    public bool IsPlace => Latitude is not null && Longitude is not null;
}
