using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Abstractions;

/// <summary>Luogo trovato su OpenStreetMap, pronto per essere salvato come punto di interesse.</summary>
public record GeocodingResult(
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OsmRef,
    string? OsmTag);

public class GeocodingUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

public interface IGeocodingService
{
    /// <summary>Ricerca testuale; se indicato, privilegia i risultati vicini al punto (lat, lon).</summary>
    Task<IReadOnlyList<GeocodingResult>> SearchAsync(string query, double? latitude, double? longitude, int limit, CancellationToken ct = default);

    /// <summary>Luogo o indirizzo più vicino alle coordinate (tocco sulla mappa).</summary>
    Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, CancellationToken ct = default);
}
