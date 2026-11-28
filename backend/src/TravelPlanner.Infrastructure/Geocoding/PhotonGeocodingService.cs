using System.Globalization;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Infrastructure.Geocoding;

public class GeocodingOptions
{
    public const string SectionName = "Geocoding";

    /// <summary>
    /// Istanza Photon. In sviluppo si può usare quella pubblica (uso moderato); in produzione va self-hosted
    /// insieme agli estratti OSM delle regioni configurate.
    /// </summary>
    public string PhotonBaseUrl { get; set; } = "https://photon.komoot.io";

    /// <summary>Lingua dei risultati supportata dall'istanza (es. "en", "de"); vuota = nomi locali.</summary>
    public string? Language { get; set; }

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(8);
}

/// <summary>Ricerca luoghi su OpenStreetMap tramite Photon (https://github.com/komoot/photon).</summary>
public class PhotonGeocodingService(HttpClient http, IOptions<GeocodingOptions> options, ILogger<PhotonGeocodingService> logger) : IGeocodingService
{
    private readonly GeocodingOptions _options = options.Value;

    public async Task<IReadOnlyList<GeocodingResult>> SearchAsync(string query, double? latitude, double? longitude, int limit, CancellationToken ct = default)
    {
        var url = $"api?q={Uri.EscapeDataString(query)}&limit={limit}";
        if (latitude is { } lat && longitude is { } lon)
            url += $"&lat={Format(lat)}&lon={Format(lon)}";
        var collection = await GetAsync(url, ct);
        return collection.Features.Select(ToResult).OfType<GeocodingResult>().ToList();
    }

    public async Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, CancellationToken ct = default)
    {
        var collection = await GetAsync($"reverse?lat={Format(latitude)}&lon={Format(longitude)}&limit=1", ct);
        return collection.Features.Select(ToResult).OfType<GeocodingResult>().FirstOrDefault();
    }

    private async Task<PhotonFeatureCollection> GetAsync(string relativeUrl, CancellationToken ct)
    {
        if (!string.IsNullOrEmpty(_options.Language))
            relativeUrl += $"&lang={Uri.EscapeDataString(_options.Language)}";
        try
        {
            return await http.GetFromJsonAsync<PhotonFeatureCollection>(relativeUrl, ct) ?? new PhotonFeatureCollection();
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException && !ct.IsCancellationRequested)
        {
            logger.LogWarning(e, "Ricerca Photon non riuscita: {Url}", relativeUrl);
            throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.", e);
        }
    }

    internal static GeocodingResult? ToResult(PhotonFeature feature)
    {
        if (feature.Geometry?.Coordinates is not [var lon, var lat, ..])
            return null;

        var p = feature.Properties ?? new PhotonProperties();
        var street = string.Join(' ', new[] { p.Street, p.HouseNumber }.Where(s => !string.IsNullOrWhiteSpace(s)));
        var locality = string.Join(' ', new[] { p.Postcode, p.City ?? p.Town ?? p.Village }.Where(s => !string.IsNullOrWhiteSpace(s)));
        var addressParts = new[] { street, locality, p.Country }.Where(s => !string.IsNullOrWhiteSpace(s)).ToList();
        var address = addressParts.Count > 0 ? string.Join(", ", addressParts) : null;
        var name = p.Name ?? (street.Length > 0 ? street : address);
        if (string.IsNullOrWhiteSpace(name))
            return null;

        var osmRef = p.OsmType switch
        {
            "N" => $"node/{p.OsmId}",
            "W" => $"way/{p.OsmId}",
            "R" => $"relation/{p.OsmId}",
            _ => null,
        };
        var osmTag = p.OsmKey is null ? null : $"{p.OsmKey}={p.OsmValue}";
        return new GeocodingResult(name, lat, lon, address, MapCategory(p.OsmKey, p.OsmValue), osmRef, osmTag);
    }

    /// <summary>Traduce la coppia chiave/valore OSM nella categoria dell'app.</summary>
    internal static PlaceCategory MapCategory(string? key, string? value) => (key, value) switch
    {
        ("tourism", "museum" or "gallery") => PlaceCategory.Museum,
        ("tourism", "viewpoint") => PlaceCategory.Viewpoint,
        ("tourism", "hotel" or "hostel" or "guest_house" or "apartment" or "motel" or "camp_site" or "chalet") => PlaceCategory.Accommodation,
        ("tourism", _) or ("historic", _) => PlaceCategory.Sight,
        ("amenity", "restaurant" or "fast_food" or "food_court") => PlaceCategory.Restaurant,
        ("amenity", "cafe" or "ice_cream") => PlaceCategory.Cafe,
        ("amenity", "bar" or "pub" or "biergarten") => PlaceCategory.Bar,
        ("amenity", "bus_station" or "ferry_terminal") => PlaceCategory.Transport,
        ("amenity", "place_of_worship" or "theatre" or "arts_centre") => PlaceCategory.Sight,
        ("shop", _) => PlaceCategory.Shop,
        ("leisure", "park" or "garden" or "nature_reserve") => PlaceCategory.Park,
        ("railway", "station" or "halt" or "tram_stop" or "subway_entrance") => PlaceCategory.Transport,
        ("public_transport", _) or ("aeroway", "aerodrome" or "terminal") => PlaceCategory.Transport,
        ("highway", "bus_stop") => PlaceCategory.Transport,
        _ => PlaceCategory.Other,
    };

    private static string Format(double value) => value.ToString("0.######", CultureInfo.InvariantCulture);
}

internal class PhotonFeatureCollection
{
    [JsonPropertyName("features")]
    public List<PhotonFeature> Features { get; set; } = [];
}

internal class PhotonFeature
{
    [JsonPropertyName("geometry")]
    public PhotonGeometry? Geometry { get; set; }

    [JsonPropertyName("properties")]
    public PhotonProperties? Properties { get; set; }
}

internal class PhotonGeometry
{
    [JsonPropertyName("coordinates")]
    public double[]? Coordinates { get; set; }
}

internal class PhotonProperties
{
    [JsonPropertyName("name")] public string? Name { get; set; }
    [JsonPropertyName("street")] public string? Street { get; set; }
    [JsonPropertyName("housenumber")] public string? HouseNumber { get; set; }
    [JsonPropertyName("postcode")] public string? Postcode { get; set; }
    [JsonPropertyName("city")] public string? City { get; set; }
    [JsonPropertyName("town")] public string? Town { get; set; }
    [JsonPropertyName("village")] public string? Village { get; set; }
    [JsonPropertyName("country")] public string? Country { get; set; }
    [JsonPropertyName("osm_type")] public string? OsmType { get; set; }
    [JsonPropertyName("osm_id")] public long? OsmId { get; set; }
    [JsonPropertyName("osm_key")] public string? OsmKey { get; set; }
    [JsonPropertyName("osm_value")] public string? OsmValue { get; set; }
}
