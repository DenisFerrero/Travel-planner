namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Lista modello personale (es. "Weekend in città", "Montagna"): voci da fare e bagagli da aggiungere con un tocco a
/// un viaggio. La vede e la usa solo chi l'ha creata.
/// </summary>
public class ChecklistTemplate
{
    public const int MaxNameLength = 80;
    public const int MaxItems = 200;
    public const int MaxPerUser = 50;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid OwnerId { get; set; }

    public required string Name { get; set; }

    /// <summary>Voci in ordine, prima le cose da fare e poi i bagagli.</summary>
    public List<ChecklistTemplateItem> Items { get; set; } = [];

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }
}

/// <summary>Voce di una lista modello: come una voce del viaggio, ma senza incaricato e con la scadenza relativa.</summary>
/// <param name="DueDaysBefore">Solo cose da fare: scadenza in giorni prima della partenza (negativa = durante il viaggio).</param>
public record ChecklistTemplateItem(ChecklistKind Kind, string Text, string? Notes, bool PerPerson, int? DueDaysBefore);
