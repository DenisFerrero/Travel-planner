using System.Globalization;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Infrastructure.Geocoding;

/// <summary>
/// Punti di interesse intorno a una posizione dall'Overpass API (https://wiki.openstreetmap.org/wiki/Overpass_API):
/// una sola richiesta con tutti i tag in "o", "out center" per avere un punto anche dalle aree. L'indirizzo è
/// quello configurato in Nearby:OverpassUrl (es. https://overpass-api.de/api/interpreter).
/// </summary>
public class OverpassNearbySource(HttpClient http) : INearbyPlacesSource
{
    public async Task<IReadOnlyList<NearbyOsmPlace>> AroundAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
        int limit, string? language = null, CancellationToken ct = default)
    {
        using var content = new FormUrlEncodedContent([new("data", Query(latitude, longitude, radiusMeters, osmTags, limit))]);
        using var response = await http.PostAsync("", content, ct);
        response.EnsureSuccessStatusCode();
        var result = await response.Content.ReadFromJsonAsync<OverpassResponse>(ct) ?? new OverpassResponse();
        return result.Elements.Select(e => ToPlace(e, osmTags, language)).OfType<NearbyOsmPlace>().ToList();
    }

    /// <summary>Query Overpass QL, es. <c>nwr["amenity"="toilets"](around:800,45.07,7.69);</c> per ogni tag.</summary>
    internal static string Query(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags, int limit)
    {
        var around = string.Create(CultureInfo.InvariantCulture, $"(around:{radiusMeters},{latitude:0.######},{longitude:0.######})");
        var parts = osmTags.Select(tag => tag.Split(':', 2)).Where(p => p.Length == 2)
            .Select(p => $"nwr[\"{Escape(p[0])}\"=\"{Escape(p[1])}\"]{around};");
        return $"[out:json][timeout:10];({string.Concat(parts)});out center tags {limit};";
    }

    private static string Escape(string value) => value.Replace("\\", "\\\\").Replace("\"", "\\\"");

    internal static NearbyOsmPlace? ToPlace(OverpassElement element, IReadOnlyList<string> osmTags, string? language)
    {
        var lat = element.Lat ?? element.Center?.Lat;
        var lon = element.Lon ?? element.Center?.Lon;
        if (lat is null || lon is null || element.Tags is not { } tags)
            return null;

        // Il primo dei tag cercati che l'oggetto ha davvero: serve a riconoscerne la categoria.
        var osmTag = osmTags.FirstOrDefault(t => t.Split(':', 2) is [var k, var v] && tags.GetValueOrDefault(k) == v);
        if (osmTag is null)
            return null;

        string? Tag(params string[] keys) =>
            keys.Select(k => tags.GetValueOrDefault(k)?.Trim()).FirstOrDefault(v => !string.IsNullOrEmpty(v));
        var name = Tag(language is null ? ["name"] : [$"name:{language}", "name"]) ?? Tag("brand", "operator");
        var street = string.Join(' ', new[] { Tag("addr:street"), Tag("addr:housenumber") }.Where(s => s is not null));
        var locality = string.Join(' ', new[] { Tag("addr:postcode"), Tag("addr:city") }.Where(s => s is not null));
        var address = string.Join(", ", new[] { street, locality }.Where(s => s.Length > 0));
        return new NearbyOsmPlace(
            name,
            lat.Value,
            lon.Value,
            address.Length > 0 ? address : null,
            osmTag.Split(':', 2) is [var key, var value] ? PhotonGeocodingService.MapCategory(key, value) : PlaceCategory.Other,
            $"{element.Type}/{element.Id}",
            osmTag.Replace(':', '='),
            Limit(Tag("opening_hours"), 255),
            Limit(Tag("website", "contact:website", "url"), 500),
            Limit(Tag("phone", "contact:phone"), 50));
    }

    private static string? Limit(string? value, int max) => value is not null && value.Length <= max ? value : null;
}

internal class OverpassResponse
{
    [JsonPropertyName("elements")]
    public List<OverpassElement> Elements { get; set; } = [];
}

internal class OverpassElement
{
    [JsonPropertyName("type")] public string Type { get; set; } = "node";
    [JsonPropertyName("id")] public long Id { get; set; }
    [JsonPropertyName("lat")] public double? Lat { get; set; }
    [JsonPropertyName("lon")] public double? Lon { get; set; }
    [JsonPropertyName("center")] public OverpassCenter? Center { get; set; }
    [JsonPropertyName("tags")] public Dictionary<string, string>? Tags { get; set; }
}

internal class OverpassCenter
{
    [JsonPropertyName("lat")] public double Lat { get; set; }
    [JsonPropertyName("lon")] public double Lon { get; set; }
}
