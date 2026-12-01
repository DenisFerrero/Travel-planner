namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Avviso di pioggia già inviato al gruppo per una giornata: uno solo per giornata e data, anche se la previsione
/// cambia dopo.
/// </summary>
public class RainAlert
{
    public Guid DayId { get; set; }

    public DateOnly Date { get; set; }

    public Guid TripId { get; set; }

    public DateTimeOffset SentAt { get; set; }

    /// <summary>Minuto della giornata da cui era prevista la pioggia.</summary>
    public int FromMinute { get; set; }

    /// <summary>Tappe all'aperto sotto la pioggia.</summary>
    public int Stops { get; set; }
}
