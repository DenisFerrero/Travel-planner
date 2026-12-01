using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Abstractions;

/// <summary>
/// Luogo trovato su OpenStreetMap, pronto per essere salvato come punto di interesse. Orari di apertura (formato OSM),
/// sito e telefono ci sono solo se l'istanza di ricerca li ha importati (Photon con -extra-tags).
/// </summary>
public record GeocodingResult(
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OsmRef,
    string? OsmTag,
    string? OpeningHours = null,
    string? Website = null,
    string? Phone = null);

public class GeocodingUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

public interface IGeocodingService
{
    /// <summary>
    /// Ricerca testuale; se indicato, privilegia i risultati vicini al punto (lat, lon). I nomi sono nella lingua
    /// indicata ("it", "en") dove OpenStreetMap ha la traduzione.
    /// </summary>
    Task<IReadOnlyList<GeocodingResult>> SearchAsync(string query, double? latitude, double? longitude, int limit, string? language = null, CancellationToken ct = default);

    /// <summary>Luogo o indirizzo più vicino alle coordinate (tocco sulla mappa).</summary>
    Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, string? language = null, CancellationToken ct = default);

    /// <summary>
    /// Luoghi con almeno uno dei tag OSM indicati ("amenity:pharmacy") entro il raggio, dai più vicini. Photon conosce
    /// solo gli oggetti con un nome.
    /// </summary>
    Task<IReadOnlyList<GeocodingResult>> NearbyAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
        int limit, string? language = null, CancellationToken ct = default);
}
