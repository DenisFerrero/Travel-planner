using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Routing;

public record GeoPoint(double Latitude, double Longitude);

/// <summary>
/// Un'alternativa di percorso. Per i mezzi pubblici <see cref="StartMinute"/>/<see cref="EndMinute"/> sono minuti
/// dalla mezzanotte della giornata (orario locale del viaggio) e <see cref="Steps"/> descrive i tratti.
/// <see cref="Path"/> è la sequenza di punti [lat, lon].
/// </summary>
public record RouteOption(
    int DurationSeconds,
    int DistanceMeters,
    double[][] Path,
    string? Summary = null,
    List<TransitStep>? Steps = null,
    int? StartMinute = null,
    int? EndMinute = null,
    bool Indicative = false);

/// <summary>Tratto di un itinerario con i mezzi: a piedi oppure su una linea (bus, tram, metro, treno).</summary>
public record TransitStep(
    string Mode,
    string? Line,
    string? Headsign,
    string? From,
    string? To,
    int StartMinute,
    int EndMinute,
    int DistanceMeters,
    double[][] Path);

/// <summary>Il servizio di percorsi non risponde o è disattivato: si ripiega sulla stima in linea d'aria.</summary>
public class RoutingUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Percorsi a piedi, in bici e in auto (Valhalla).</summary>
public interface IStreetRoutingProvider
{
    /// <summary>
    /// Percorso da <paramref name="locations"/>[0] all'ultimo punto passando per quelli intermedi.
    /// Alternative ordinate dalla più veloce (solo senza punti intermedi); vuoto se non esiste un percorso.
    /// </summary>
    Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, IReadOnlyList<GeoPoint> locations, CancellationToken ct = default);

    /// <summary>Tempi in secondi tra tutte le coppie di punti; null dove non esiste un percorso.</summary>
    Task<int?[][]> MatrixAsync(TravelMode mode, IReadOnlyList<GeoPoint> points, CancellationToken ct = default);

    Task<bool> ProbeAsync(CancellationToken ct = default);
}

/// <summary>Itinerari con i mezzi pubblici (OpenTripPlanner).</summary>
public interface ITransitRoutingProvider
{
    /// <param name="day">Giornata della tappa, riferimento per i minuti restituiti.</param>
    /// <param name="departure">Ora locale di partenza (data e ora nel fuso del viaggio); con <paramref name="arriveBy"/> l'ora entro cui arrivare.</param>
    /// <param name="arriveBy">Cerca gli itinerari che arrivano entro <paramref name="departure"/> (es. in stazione prima del treno).</param>
    Task<IReadOnlyList<RouteOption>> PlanAsync(GeoPoint from, GeoPoint to, DateOnly day, DateTime departure, string timeZone, CancellationToken ct = default,
        bool arriveBy = false);

    Task<bool> ProbeAsync(CancellationToken ct = default);
}
