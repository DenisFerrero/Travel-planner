using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Tests.Infrastructure;

public class FakeGeocodingService : IGeocodingService
{
    public bool Unavailable { get; set; }

    public (string Query, double? Lat, double? Lon, int Limit, string? Language)? LastSearch { get; private set; }

    public Task<IReadOnlyList<GeocodingResult>> SearchAsync(string query, double? latitude, double? longitude, int limit, string? language = null, CancellationToken ct = default)
    {
        if (Unavailable)
            throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.");
        LastSearch = (query, latitude, longitude, limit, language);
        IReadOnlyList<GeocodingResult> results =
        [
            new("Colosseo", 41.8902, 12.4922, "Piazza del Colosseo, 00184 Roma, Italia", PlaceCategory.Sight, "way/27765390", "historic=monument"),
        ];
        return Task.FromResult(results);
    }

    public (double Lat, double Lon, int Radius, IReadOnlyList<string> Tags, string? Language)? LastNearby { get; private set; }

    /// <summary>Risultati della ricerca dei luoghi vicini (Photon li dà dal più vicino).</summary>
    public List<GeocodingResult> Nearby { get; } =
    [
        new("Caffè del Colosseo", 41.8907, 12.4930, "Via Celio Vibenna, 00184 Roma", PlaceCategory.Cafe, "node/1", "amenity=cafe",
            OpeningHours: "Mo-Su 08:00-20:00"),
        new("Bar Lontano", 41.9000, 12.5100, null, PlaceCategory.Bar, "node/2", "amenity=bar"),
    ];

    public Task<IReadOnlyList<GeocodingResult>> NearbyAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
        int limit, string? language = null, CancellationToken ct = default)
    {
        if (Unavailable)
            throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.");
        LastNearby = (latitude, longitude, radiusMeters, osmTags, language);
        return Task.FromResult<IReadOnlyList<GeocodingResult>>(Nearby.ToList());
    }

    public Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, string? language = null, CancellationToken ct = default) =>
        Task.FromResult<GeocodingResult?>(latitude > 80 ? null : new("Via dei Fori Imperiali", latitude, longitude, "00186 Roma, Italia", PlaceCategory.Other, null, "highway=pedestrian"));
}
