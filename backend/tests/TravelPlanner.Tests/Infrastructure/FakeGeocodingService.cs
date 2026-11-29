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

    public Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, string? language = null, CancellationToken ct = default) =>
        Task.FromResult<GeocodingResult?>(latitude > 80 ? null : new("Via dei Fori Imperiali", latitude, longitude, "00186 Roma, Italia", PlaceCategory.Other, null, "highway=pedestrian"));
}
