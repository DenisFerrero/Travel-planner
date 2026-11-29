using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Domain.Routing;

/// <summary>
/// Percorsi già calcolati tra due punti, condivisi tra viaggi e utenti: sono dati derivati da OSM/GTFS,
/// non stato del viaggio, quindi non passano dal registro modifiche.
/// </summary>
public class RouteCacheEntry
{
    /// <summary>Mezzo, coordinate arrotondate e (per i mezzi pubblici) data e ora di partenza.</summary>
    public required string Key { get; set; }

    public TravelMode Mode { get; set; }

    /// <summary>Servizio che ha calcolato il percorso: valhalla oppure otp.</summary>
    public required string Provider { get; set; }

    /// <summary>Alternative proposte (JSON).</summary>
    public required string Options { get; set; }

    public DateTimeOffset CreatedAt { get; set; }
}
