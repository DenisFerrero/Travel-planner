using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Abstractions;

/// <summary>
/// Punto di interesse trovato intorno a una posizione da una fonte diretta di OpenStreetMap (Overpass). A differenza
/// di Photon comprende anche gli oggetti senza nome (bagni, bancomat, parcheggi): <see cref="Name"/> può mancare.
/// </summary>
public record NearbyOsmPlace(
    string? Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string OsmRef,
    string OsmTag,
    string? OpeningHours,
    string? Website,
    string? Phone);

/// <summary>Ricerca per tag OSM in un raggio (Overpass API, facoltativa: Nearby:OverpassUrl).</summary>
public interface INearbyPlacesSource
{
    /// <param name="osmTags">Tag cercati, come "amenity:toilets" (basta uno).</param>
    Task<IReadOnlyList<NearbyOsmPlace>> AroundAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
        int limit, string? language = null, CancellationToken ct = default);
}
